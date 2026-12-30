## The left express is being shunted off the harbour road. Catch the through carrier,
## cross customs and ride the lock viaduct back down to the export quay.
extends RefCounted

func _pitch(kind: String, gap: float) -> float:
	return (float(LevelCatalog.vehicle(kind).length) + LevelTuning.gap(gap)) / LevelTuning.traffic()

# Each port truck approaches its merge on the service road, then joins the
# express at convoy speed. front is its nose projected back at express speed.
func _port_merge(b: LevelBuilder, id: String, kind: String, lane: int, front: float,
		merge_time: float, approach: float) -> LevelBuilder.FlowPart:
	var delta := 13.0 - approach
	var ramp_time := LevelTuning.along(delta) / LevelSim.ACCEL
	var nose := front + delta * (merge_time - ramp_time * 0.5)
	var centre := nose - 0.5 * float(LevelCatalog.vehicle(kind).length) / LevelTuning.traffic()
	return b.vehicle(id, kind, lane, nose, approach).speed_zone(centre + approach * (merge_time - ramp_time), 1500, 13)

func define(b: LevelBuilder) -> void:
	b.level("w1-02-fast-lane", "Fast Lane").world(1, 2).rules("build3")
	b.idea("Outrun the shunt, take the high road and drop right to the ferry")
	b.look("night_port").music("w1").random_seed(102)
	b.dress("viaduct_water").dress("container_yard", 155)
	# The lock curls left over the missing deck. The quay doubles back
	# below it, so the catch is across the bend while the carrier climbs.
	b.road().lanes(3).straight(100).arc(43, 88).straight(52).arc(-55, 85) \
		.straight(260).arc(32, 100).arc(81, 63) \
		.straight(111).arc(-65, 96).straight(260) \
		.exit("express_exit", 93, "left", 50, 8).entry("inspection_entry", 173, "right", 48) \
		.exit("postal_yard", 388, "right", 45, 6.0)
	b.section("expressway").at(40)
	var pace := 13.0
	var front := 40.0
	var spacing := _pitch("van", 2.5)
	b.cluster("express").at(front + spacing).speed(pace + 2) \
		.add("van", 2, spacing * LevelTuning.traffic() / LevelTuning.reach()).leaves("brake") \
		.add("van", 2).leaves("brake")
	b.start_on("express", 2)
	b.extreme_beam(359, [1, 2, 3], 13.7)
	b.extreme_hold(3.4)
	front += spacing

	# A short gap forward and a full lane right. The express closes on the
	# slower ramp while the carrier cuts in from the outside lane.
	front += _pitch("carrier", 11.75)
	var through := b.vehicle("through", "carrier", 3, front, pace).cut_in(front + 16, 2, 1.2).leaves("tip")
	# The pilot starts its exit one rig length ahead of the player's van.
	b.vehicle("pilot", "van", 1, front + 5, pace + 2).take_exit("express_exit", 40).leaves("brake")
	b.coin_arc_on("merge", "inspection_1", 0, -10, -3, 4, 4.3, 0.55)
	b.coin_arc_on("sling", "hoist_tank", 0, -10, -2, 4, 4.4, 0.55)
	b.coin_arc_on("lock", "lock_pilot", 0, -9, -2, 4, 4.3, 0.55)
	b.coin_arc_on("quayside", "quay_tank", 0, -10, -3, 4, 4.25, 0.55)
	b.coin_on("ramp", "through", 0, -5, 3.3)
	b.board("exit_board", 66, "LEFT LANE EXIT ONLY")
	var shunt := b.hazard("shunt", "cluster_ram").at(91).lanes([2]).warn(1.5) \
		.param("push", 2.8).param("cluster", "express").param("shove", "off").param("side", "left").starts_off()
	# The longer flight spends more time above the ram. Bring the ramp back
	# to its near shoulder for the shortest warning.
	if LevelReach.air_time(0) > 0.85:
		through.on("brutal", {"front": front - 1.6})
		# Start the shove while the slower-falling runner can still clear its face.
		shunt.warn(1.05)
		shunt.on("brutal", {"warn": 1.05})
	b.event("shunt_call").at_start().hazard("shunt", "fire")

	front += _pitch("tanker", 7.0)
	var escort := 2.3
	b.cluster("inspection").at(front).speed(pace) \
		.add("tanker", 2).leaves("road_end") \
		.add("van", 3, escort * LevelTuning.traffic() / LevelTuning.reach()).leaves("brake")
	front += _pitch("van", 6.65)
	var mail := _pitch("van", 2.5)
	b.cluster("mail").at(front + mail).speed(pace) \
		.add("van", 2, mail * LevelTuning.traffic() / LevelTuning.reach()).take_exit("postal_yard", 144).leaves("tip") \
		.add("van", 1).leaves("brake")
	front += mail
	# A low beam across the tanker and mail lanes catches a rider standing
	# upright. The long jump to the mail van clears it above the beam.
	b.hazard("mail_scan", "laser").at(172.5).lanes([1, 2]).cycle(60, 6, 3.7).warn(2.1) \
		.param("height", 4.18).param("thick", 0.42).param("mode", "pulse") \
		.on("extreme", {"at": 165.0})
	# Shear the escort's roof as the runner approaches it.
	b.hazard("inspection_scanner", "laser").at(159).lanes([3]).cycle(30, 1.05, 5.35) \
		.param("height", 2.75).param("thick", 0.75).param("mode", "sweep").param("side", "right").warn(1.5)
	front += _pitch("van", 7.4)
	var load := _pitch("flatbed_crates", 2.8)
	b.cluster("customs").at(front + load).speed(pace) \
		.add("van", 1, load * LevelTuning.traffic() / LevelTuning.reach()).leaves("brake") \
		.add("flatbed_crates", 2).leaves("tip")
	b.coin_on("mail_coin", "mail_2", 0, 0.5, 4.0)
	b.coin_on("customs_grip", "customs_2", 0, -7.45, 1.55)
	var customs_mark := front + load + pace * (11.8 + 8.0 * (LevelReach.air_time(0) - 0.697))
	front += load
	b.hazard("customs_load", "load_spill").at(customs_mark - 13).lanes([2]).param("ahead", -12).param("within", 150) \
		.param("swerve_to", 3).warn(1.4)
	b.event("unload").when_player_passes(customs_mark - 62).hazard("customs_load", "fire")
	b.event("intro").at_start().narrate("w1.l2.intro.a")
	b.event("finish_call").at_finish().narrate("w1.l2.finish.a")
	b.say("w1.l2.intro.a", "spectator", "They're shoving us left! Catch the ramp on the right.")
	b.say("w1.l2.finish.a", "spectator", "Good lane sense. You'd have made a fine driver.")
	b.moment("wrong_way_express", 90, "signature", "Leave the express for the through carrier as the ram pushes left")
	b.moment("scan", 171, "timing", "Follow the tanker past the sheared escort")
	b.moment("customs_catch", customs_mark - 5, "pressure", "Catch the side of the unstrapping customs truck")

	# Past customs, the ship hoist hangs directly over the outbound lane.
	# Board the low ramp, then follow the tanker cutting into the inner lane.
	var fast_traffic := LevelTuning.traffic() > 1.15
	var extra_air := LevelReach.air_time(0) - 0.697
	var long_flight := extra_air > 0.15
	# Longer jumps on Loose need extra time before the lock and again at the quay.
	var lock_delay := 3.0 if long_flight else 0.0
	var quay_delay := 4.5 if long_flight else 0.0
	front += _pitch("carrier", 0.8)
	_port_merge(b, "harbour_ramp", "carrier", 1, front, 12.6, 9).leaves("brake")
	# Restart before the tanker comes alongside so there is time to line up
	# the jump to the open deck before the lower road runs out.
	var crane_time := 16.0 if long_flight else 15.4 + 4 * extra_air
	var crane_checkpoint := front + pace * crane_time - (8 if long_flight else 3)
	var hoist := front + pace * 17.5
	front += _pitch("tanker", 3.1)
	_port_merge(b, "hoist_tank", "tanker", 2, front, (16.6 if long_flight else 17.2) + 9 * extra_air, 10 - 9 * extra_air).cut_in(300, 1, 1.5).leaves("tip") \
		.on("easy", {"shift": -2.0 if long_flight else 0.0})
	b.hazard("ship_hoist", "wrecking_ball").at(hoist + 8).lanes([3]).cycle(4.0, 1.45, 1.5 + 6 * extra_air) \
		.param("side", "left").param("reach", 0.4).warn(1.9)
	b.moment("under_hoist", hoist, "pressure", "Take the inner tanker while the ship crane swings across the outer lane")
	# Lane zero rises over the lock while the lower road ends at the water.
	# Keep the landing open. Run up the deck and jump from the cab to the pilot.
	front += _pitch("flatbed", 5.6 if long_flight else 8.6)
	_port_merge(b, "lock_load", "flatbed", 0, front, 19.8 + lock_delay - 10 * extra_air, 9.5 + 3 * extra_air).leaves("tip").on("extreme", {"kinds": ["carrier"]})
	var lock_start := front + pace * (16 + lock_delay) - 40
	front += _pitch("tanker", 6.3)
	# Give the cab jumper room to catch the walkway as the pilot accelerates.
	var pilot_front := front - 0.75 / LevelTuning.traffic()
	_port_merge(b, "lock_pilot", "tanker", 0, pilot_front, 23.7 + lock_delay - 10 * extra_air, 7 + 5 * extra_air).leaves("brake")
	front += _pitch("carrier", 6.5)
	_port_merge(b, "lock_carrier", "carrier", 0, front, 27.5 + lock_delay - 10 * extra_air, 7 + 3 * extra_air).leaves("tip") \
		.on("brutal", {"shift": -3.5 if fast_traffic else 0.0})
	# Bank the landing on the carrier. The rear ramp reaches the checkpoint
	# before the upper deck climbs away, leaving room to line up the drop.
	var lock_time := 28.0 if long_flight else 27.0 - 6 * extra_air
	var lock_checkpoint := front + pace * lock_time - 17.0 / LevelTuning.traffic()
	var lock_lip := front + pace * (27.5 + quay_delay + 7 * extra_air)
	b.road().upper("lock_viaduct", "left", 1, lock_start, lock_lip + 76,
		[[lock_start, 0.45], [lock_start + 96, 0.9], [lock_lip - 30, 4.3], [lock_lip + 18, 7.5], [lock_lip + 76, 7.5]], 2.8) \
		.gap("harbour_lock", lock_start + 76, lock_lip - 36, "water")
	b.dress("viaduct_water", lock_start).dress("bridge_approach", lock_lip)
	b.board("lock_detour", lock_start - 13, "ROAD OUT  /  HIGH LEFT")
	b.board("quay_drop", lock_lip - 51, "DROP RIGHT  /  FERRY")
	b.moment("lock_transfer", lock_start + 48, "precision", "Jump left before the hoist tanker drops into the lock")
	b.moment("quay_drop", lock_lip + 18, "precision", "Drop two storeys onto the tanker around the bend")
	b.moment("on_the_lock", lock_lip - 50, "pressure", "Ride the raised service road above the harbour lock")
	# Drop from the elevated carrier to the quay and follow the loading lane
	# round the last bend. The final loose load takes the outside escape.
	front += _pitch("tanker", 1.3)
	var quay := _port_merge(b, "quay_tank", "tanker", 1, front, 31.9 + quay_delay - 5.4 * extra_air, 0.35).leaves("brake")
	if long_flight:
		quay.on("brutal", {"kinds": ["carrier"], "shift": 2.5 / LevelTuning.reach()})
	front += _pitch("carrier", 6.2)
	_port_merge(b, "quay_ramp", "carrier", 2, front, 34.05 + quay_delay - 3 * extra_air, 1.0).leaves("tip")
	front += _pitch("flatbed_crates", 6.3)
	var freight := _port_merge(b, "export_load", "flatbed_crates", 2, front, 37.4 + quay_delay, 1.0).leaves("tip")
	front += _pitch("van", 4.9)
	var exit_van := _port_merge(b, "exit_van", "van", 1, front, 40.95 + quay_delay, 1.6).leaves("brake")
	if fast_traffic:
		exit_van.on("brutal", {"shift": 0.6 if long_flight else -3.0})
	var customs := front + pace * (43.65 + quay_delay + 0.4 * extra_air)
	freight.cut_in(customs - 38, 3, 2.0)
	b.hazard("export_spill", "load_spill").at(customs - 51).lanes([2]).param("ahead", -16) \
		.param("within", 90).param("swerve_to", 3).warn(1.6).starts_off()
	b.event("export_call").when_player_passes(customs - 94).hazard("export_spill", "fire").music("last_stretch")
	b.moment("export_jump", customs - 49, "pressure", "Leave the tipping container load for the customs van")
	# The van turns left into customs. The boarding ramp runs past it on the right.
	# Leave a full jump to the carrier, with the split in view before takeoff.
	var ferry := front + _pitch("carrier", 4.0)
	b.road().exit("customs_return", customs + (76.0 if long_flight else 95.0), "left", 42, 5.5)
	exit_van.take_exit("customs_return", 143)
	var boarding_ramp := _port_merge(b, "ferry_carrier", "carrier", 2, ferry, 51.0 if long_flight else 44.2, 2.5).leaves("tip")
	if not long_flight:
		boarding_ramp.on("brutal", {"shift": -1})
	b.board("ferry_board", customs + 8, "CUSTOMS LEFT  /  FERRY RIGHT")
	b.moment("ferry_boarding", customs - 2, "payoff", "Leave the customs van as it peels left and catch the illuminated boarding ramp on the right")
	b.coin_on("ferry_ticket", "ferry_carrier", 0, -9, 3.2)
	# Pickups (level rule: each opens a faster or riskier line; the safe line and three stars never need one).
	# A Coin Magnet over the through carrier's deck: the merge arc over the inspection tanker and the mail coin come
	# to a runner who keeps to the fast cross-lane jumps instead of detouring onto each roof for them.
	b.pickup("p_magnet", "coin_magnet", 113.4, 2.3, 4.8)
	# A Freeze on the harbour ramp's deck: held, the ship hoist lets a runner take the outer lane under it
	# instead of waiting for the inner tanker.
	b.pickup("p_freeze", "freeze", 326.1, 0.84, 4.8)
	b.section("ship_crane").at(crane_checkpoint).time(crane_time)
	b.start_on("harbour_ramp", 0)
	b.section("lock_span").at(lock_checkpoint).time(lock_time)
	b.start_on("lock_carrier", 0)
	b.finish(ferry + pace * (45.45 + quay_delay))
	# The faster boarding line shortens the run. Keep the original
	# allowance on First for its slower approach to the lock.
	if fast_traffic:
		b.stars(54.0 + quay_delay, 56.25 + quay_delay, 76 + quay_delay)
	else:
		b.stars(59.5, 62, 81)
	b.ranks(0, 8000, 14000, 19500)
	b.dare("no-slide", "Clear the freight locks without sliding")
