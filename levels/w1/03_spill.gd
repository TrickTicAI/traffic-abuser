## The load spills at the yard junction. Vault the loose cargo and catch
## the wash truck, then take the crossing van to the outbound wharf.
extends RefCounted

# Distance between bumpers in the cluster word's jump-scaled units.
func _pitch(kind: String, clear: float) -> float:
	return float(LevelCatalog.VEHICLES[kind].length) / LevelTuning.reach() + clear

# Service traffic accelerates into the delivery stream as it clears the
# warehouse. Keep the short final merge in step with the longer flight.
func _merge_geometry(kind: String, front: float, approach: float, meeting: float) -> Vector2:
	var delta := 17.0 - approach
	var accelerating := LevelTuning.along(delta) / LevelSim.ACCEL
	var first := front + delta * (meeting - accelerating * 0.5)
	var centre := first - float(LevelCatalog.vehicle(kind).length) / (2 * LevelTuning.traffic())
	return Vector2(first, centre + approach * (meeting - accelerating))

func _delivery(b: LevelBuilder, id: String, kind: String, lane: int, front: float,
		approach: float, meeting: float) -> LevelBuilder.FlowPart:
	var merge := _merge_geometry(kind, front, approach, meeting)
	return b.vehicle(id, kind, lane, merge.x, approach).speed_zone(merge.y, 1500, 17.0)

func define(b: LevelBuilder) -> void:
	b.level("w1-03-spill", "Spill").world(1, 3).rules("build3")
	b.idea("Dodge the spill, clear the broken apron and ride a van across the dock")
	b.look("night_port").music("w1").random_seed(103)
	b.dress("port_approach").dress("container_yard", 175).dress("viaduct_water", 945)
	# The apron ends before the tow truck. Its ramp starts entirely on the
	# far bank, moving slowly up the slope as the wash pair reaches the cut.
	var scale := LevelTuning.traffic()
	var fast_traffic := scale > 1.15
	var air_shift := LevelReach.air_time(0) - 0.697
	var short_jump := fast_traffic and air_shift < 0.15
	var lip := 1041.0 + 12.0 * 17.0 * air_shift
	var bank := lip + LevelTuning.gap(8.5) / scale
	var receiver := bank + float(LevelCatalog.vehicle("carrier").length) / scale
	if short_jump:
		# Bring the loading ramp within the shorter jump from the wash tanker.
		receiver -= 4.0 / scale
	# Beyond the apron only the customs van connects the two wharves.
	# Keep these offsets in physical metres, including the tow's travel.
	var tow_nose := receiver + 0.23 * 49
	var cross := tow_nose + 9.5 / scale
	var stripe := cross + 66.0 / scale
	var bend_end := 170.0 + deg_to_rad(96.0) * 79.0
	b.road().lanes(3).straight(170).arc(-96, 79).straight(175).arc(62, 100).straight(78).arc(-48, 112) \
		.straight(lip - bend_end - 32 - 175 - deg_to_rad(62.0) * 100 - 78 - deg_to_rad(48.0) * 112) \
		.straight(32, -5).straight(bank - lip).straight(19, 2.5).straight(cross - bank + 1).arc(74, 55).straight(105) \
		.gap("missing_apron", lip, bank, "water") \
		.gap("tow_cut", tow_nose + 2.0 / scale, cross - 5.0 / scale, "water") \
		.exit("warehouse_exit", 476, "left", 45, 9).entry("loading_bay", 607, "right", 51) \
		.exit("dray_depot", 625, "left", 50, 8).exit("dispatch_yard", 800, "left", 60, 7).exit("service_bay", 875, "right", 50, 7) \
		.exit("returns_dock", 860, "left", 40, 5).exit("wash_yard", lip - 80, "right", 30, 5)
	b.crossing("yard_junction").at(328).lanes(1).warn(2).ride_out(32) \
		.traffic("shuttles").lane(1).from("right").kinds(["van"]).speed(15).gaps([5]).count(2).first(4.0 if short_jump else 1.0)
	b.crossing("quarantine").at(cross).lanes(2).warn(2.5).ride_out(15) \
		.traffic("dock_shuttle").lane(1).from("right").kinds(["van"]).speed(6.0 / scale).count(1).first(49.3) \
		.on("easy", {"speed": 5.0 / scale}).on("brutal", {"speed": 7.0 / scale})
	b.finish(stripe).finish_floor(-0.5).stars(57, 59, 80)
	b.ranks(0, 6500, 11000, 16000)
	b.dare("coin-count", "Bring 15 coins through the spill", "15")
	b.section("strap_yard").at(36)

	var unit := LevelTuning.reach() / LevelTuning.traffic()
	var front := 36 + unit * _pitch("van", 2.8)
	b.cluster("straps").at(front).speed(17) \
		.add("van", 3, _pitch("van", 2.8)).leaves("road_end") \
		.add("van", 3).leaves("road_end")
	b.start_on("straps", 1)
	b.extreme_beam(111, [2, 3], 2.0)
	b.extreme_hold(3.4)
	front += unit * (_pitch("van", 6.6) + _pitch("flatbed_crates", 2.0))
	var crew := b.cluster("load_crew").at(front).speed(17) \
		.add("van", 2, _pitch("flatbed_crates", 2.0)).leaves("brake") \
		.add("flatbed_crates", 3).slide_wide(243, 1.8, 1).leaves("tip") \
		.on("brutal", {"shift": -1.25 if air_shift > 0.15 else 0.0})
	if short_jump:
		var launch: LevelBuilder.FlowPart = crew.vehicles[0]
		launch.on("brutal", {"kinds": ["carrier"]})
	front += unit * (_pitch("tanker", 6.75) + _pitch("van", 2.8))
	b.cluster("yard").at(front).speed(17) \
		.add("tanker", 2, _pitch("van", 4.8)).leaves("road_end") \
		.add("van", 3).swerve_round(169, "left", 1.3).leaves("road_end")
	front += unit * (_pitch("van", 7.0) + _pitch("carrier", 3.2))
	b.cluster("drays").at(front).speed(17) \
		.add("van", 1, _pitch("carrier", 3.2)).take_exit("dray_depot", 116).leaves("brake") \
		.add("carrier", 2).leaves("road_end")
	# At the bonded warehouse the outbound stream splits. The hoist drops its
	# container on the outer lane, and the empty carrier climbs out on the left.
	front += unit * _pitch("tanker", 5.2)
	_delivery(b, "freighter", "tanker", 2, front, 12, 16.7).leaves("road_end")
	var rigging := front + 17 * (17.5 + 4 * air_shift)
	front += unit * _pitch("carrier", 4.5)
	_delivery(b, "warehouse_ramp", "carrier", 1, front, 12, 19.8).take_exit("dispatch_yard", 140).leaves("brake") \
		.on("easy", {"shift": 0.0 if fast_traffic else 6.0})
	var bonded_checkpoint := front + 17 * 24 - 9 / LevelTuning.traffic()
	front += unit * _pitch("carrier", 6.0)
	_delivery(b, "slope", "carrier", 1, front, 9, 24.3).take_exit("service_bay", 125).leaves("tip")
	b.hazard("dock_hoist", "drop").at(rigging + 16).lanes([3]).warn(2.1) \
		.param("object", "container").param("crane", "side").starts_off()
	b.event("dock_hoist_call").when_vehicle_enters("freighter", rigging - 24, rigging - 15).hazard("dock_hoist", "fire")
	b.moment("rigging", rigging, "pressure", "Cut inside the suspended load at the warehouse fork")
	# The second rack sheds its load where the outbound lane bends.
	# The outside delivery vehicle is the clear landing.
	front += unit * _pitch("flatbed_crates", 6.0)
	_delivery(b, "transfer_load", "flatbed_crates", 2, front, 9, 27.6).take_exit("returns_dock", 110).leaves("road_end") \
		.on("easy", {"shift": 0.0 if fast_traffic else -3.5}) \
		.on("brutal", {"shift": 0.75 if air_shift > 0.15 else 0.0})
	var transfer_mark := front + 17 * (28.2 + 4 * air_shift)
	front += unit * _pitch("van", 5.7)
	var delivery := _delivery(b, "delivery_van", "van", 3, front, 9, 32.1).leaves("brake")
	if short_jump:
		# Give Sunday Driver a longer receiving deck outside the loose freight.
		delivery.on("easy", {"kinds": ["flatbed_crates"], "shift": 3})
	front += unit * _pitch("tanker", 5.5)
	_delivery(b, "cooler", "tanker", 3, front, 9, 35.8).leaves("brake")
	b.hazard("transfer_spill", "load_spill").at(transfer_mark).lanes([2]) \
		.param("ahead", -10).param("within", 82).param("swerve_to", 3).warn(1.5).starts_off()
	b.event("transfer_call").when_vehicle_enters("transfer_load", transfer_mark - 23, transfer_mark - 16).hazard("transfer_spill", "fire")
	b.moment("rotating_load", transfer_mark, "pressure", "Go to the outside truck as the transfer load breaks free")
	front += unit * _pitch("carrier", 6.0)
	var apron_checkpoint := front + 17 * 40.5 - 9.0 / scale
	_delivery(b, "apron_ramp", "carrier", 2, front, 9, 40).leaves("road_end")
	front += unit * (_pitch("tanker", 7.0) + _pitch("van", 3))
	var wash_join := _merge_geometry("van", front, 9.5, 43.0)
	var wash_turn := front + 17 * (40.0 - 2.0 * air_shift)
	var vault_mark := front + 17 * (42.2 + 3 * air_shift)
	var wash := b.cluster("wash").at(wash_join.x).speed(9.5) \
		.add("tanker", 3, _pitch("van", 3)).cut_in(wash_turn, 2, 1.45).leaves("road_end") \
		.add("van", 3).leaves("road_end")
	if short_jump:
		# The wash van takes the yard fork, opening the short line from tanker to tow.
		wash.take_exit("wash_yard", 95)
	wash.all_vehicles().speed_zone(wash_join.y, 1500, 17) \
		.on("brutal", {"shift": -2.5 if air_shift < 0.15 else 0.0}).on("extreme", {"shift": -2.5})
	b.vehicle("tow", "carrier", 2, receiver, 0.23).leaves("road_end")
	# At Flow 0 the flatbed is out of reach from the tow. The crossing
	# van runs right to left and carries a rider towards its low deck.
	var departure := cross + 21.7 / scale
	var crawl := 0.05 / scale
	b.vehicle("outbound", "flatbed", 1, departure - 50.8 * crawl, crawl) \
		.speed_zone(departure - 7.0 / scale, stripe + 60, 17).leaves("tip")
	b.board("dock_turn", lip - 35, "VAN ACROSS  /  FREIGHT LEFT")
	b.hazard("seal_scan", "laser").at(88).lanes([2, 3]).cycle(60, 5, 1.8).warn(1.5) \
		.param("height", 3.92).param("thick", 0.4).param("mode", "pulse").on("brutal", {"phase": 2.8, "active": 4.0})
	b.hazard("strap_snap", "load_spill").at(130).lanes([3]).param("ahead", -16).param("within", 100) \
		.param("length", 10).param("swerve_to", 2).param("side_kick", -4.0).warn(1.45)
	b.event("strap_call").when_player_passes(67 if air_shift > 0.15 else 55).hazard("strap_snap", "fire")
	b.hazard("girder", "drop").at(307).lanes([1]).param("object", "girder").param("crane", "side").warn(2.3)
	b.event("drop_call").when_vehicle_enters("yard_1", 270, 284).hazard("girder", "fire")
	# The tanker's own walkway is the next landing. Its red cargo flashes
	# through the turn, rolls across the walkway and drops off the left.
	b.hazard("drum", "barrels").at(vault_mark).lanes([3]).warn(1.55) \
		.param("roof", "wash").param("vehicle", 1).param("roll", "across").param("side", "left") \
		.param("roll_speed", 2.1).param("kinds", ["explosive"]).starts_off()
	var drum_cue := vault_mark - (37 if short_jump else 29)
	b.event("drum_call").when_vehicle_enters("wash_1", drum_cue, drum_cue + 8).hazard("drum", "fire")
	b.board("yard_board", 105, "CROSS TRAFFIC / LOOSE LOAD")
	b.event("intro").at_start().narrate("w1.l3.intro.a")
	b.event("last").when_player_passes(stripe - 55).music("last_stretch")
	b.event("end").at_finish().narrate("w1.l3.finish.a")
	b.say("w1.l3.intro.a", "spectator", "Hear the straps? When a load goes, be on another roof.")
	b.say("w1.l3.finish.a", "spectator", "Road closed, they said. Not to you.")
	b.coin_arc_on("drift", "yard_1", 0, -10, -5, 3, 4.3, 0.55)
	b.coin_arc_on("dispatch", "warehouse_ramp", 0, -9, -2, 4, 4.4, 0.55)
	b.coin_arc_on("chill", "cooler", 0, -10, -3, 4, 4.25, 0.55)
	b.coin_arc_on("takeoff", "apron_ramp", 0, -5, 1, 3, 4.5, 0.55)
	b.coin_on("strap", "load_crew_2", 0, -1, 4.1)
	b.coin_on("tread", "yard_1", 0, -2, 4.5)
	b.coin_arc_on("wash", "wash_1", 0, -3, 0, 3, 4.2, 0.5)
	b.coin_on("apron_grip", "tow", 0, -9.25, 1.4)
	# Pickups (level rule: each opens a faster or riskier line; the safe line and three stars never need one).
	# A Shield on the slope truck's deck: one throw forgiven, a runner can ride the transfer load through the
	# spill instead of leaving it early for the outside truck.
	b.pickup("p_shield", "shield", 585.8, 1.36, 4.5)
	# A Freeze at the front of the apron ramp: the wash tanker's drum holds still, so the tanker is boarded
	# and run without the vault.
	b.pickup("p_freeze", "freeze", 948.4, 1.75, 4.8)
	b.moment("strap_snap", 118, "teach", "Jump from the load when the straps rattle")
	var tanker_takeoff := vault_mark
	if air_shift > 0.15:
		tanker_takeoff -= 91.0
	elif short_jump:
		tanker_takeoff -= 28.0
	b.moment("drum_vault", tanker_takeoff, "signature", "Catch the wash tanker and vault its rolling drum")
	b.moment("dock_catch", lip, "precision", "Catch the tow as the wash truck goes into the water")
	b.moment("shuttle", cross, "payoff", "Ride the crossing van toward the low flatbed and jump before it runs off the wharf")

	# The slower freight reaches the checkpoint behind the warehouse ramp.
	b.section("bonded_warehouse").at(bonded_checkpoint if fast_traffic else bonded_checkpoint - 12).time(24)
	b.start_on("warehouse_ramp" if fast_traffic else "freighter", 0)

	if short_jump:
		# An outside van draws level with the empty rack after a warehouse restart.
		b.vehicle("yard_relief", "van", 3, bonded_checkpoint + 65.0 / LevelTuning.traffic(), 16.5) \
			.restart_only().leaves("brake")

	b.section("cold_store").at(apron_checkpoint).time(40.5)
	b.start_on("apron_ramp", 0)
