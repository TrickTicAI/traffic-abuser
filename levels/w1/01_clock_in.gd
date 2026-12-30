## Clock In. The night-shift convoy runs out of road at the broken quay.
## Cross to the service pier, then drop back to the vans at the time clock.
extends RefCounted

func define(b: LevelBuilder) -> void:
	b.level("w1-01-clock-in", "Clock In").world(1, 1)
	b.rules("build3")
	b.idea("When the port road ends, take the truck on the next pier")
	b.look("night_port").music("w1").random_seed(101)
	b.dress("port_approach").dress("container_yard", 310).dress("viaduct_water", 455).dress("container_yard", 680)
	# The longer-airtime preset reaches the pier from farther upstream.
	var long_hop := clampf((LevelTuning.hop(LevelTuning.now()) - 9.0) / 3.8, 0.0, 1.0)
	# The far bank must carry the whole loading flatbed, the shift
	# carrier and the bulldozer down to the end of its run at 597.
	b.road().lanes(3).straight(272).arc(-63, 84).straight(13).arc(91, 56).straight(44, 3.0).arc(32, 62).straight(245).arc(-32, 110).straight(200) \
		.exit("empty_return", 260, "right", 48, 3.5) \
		.gap("broken_quay", 538, 585, "water") \
		.upper("service_pier", "right", 1, 518, 677, [[518, 0.35], [625, 2.2], [645, 2.2], [677, 0.45]], 3.9)
	b.stars(38.5, 42, 54).kill_depth(5)
	b.ranks(0, 5000, 8500, 12000)
	b.dare("coin-line", "Take 3 tanker coins on the bend", "bend_run")
	var scale := LevelTuning.traffic()
	var short_run := scale < 1.2
	var express := scale > 1.4
	var dispatch := 69 if short_run else 75
	b.section("dispatch").at(dispatch - 5)

	# Back offsets include real vehicle lengths. Keep those lengths in world
	# metres when the movement preset widens a jumped gap.
	var back := 1.0 / LevelTuning.reach()

	b.vehicle("dispatch", "carrier", 3, dispatch, 24).speed_zone(147, 900, 18).take_exit("empty_return", 60).leaves("brake")
	b.start_on("dispatch", 0)
	b.extreme_beam(315, [2, 3], 7.5)
	b.extreme_hold(3.0)
	# Place the back bumper of each packet a jump beyond the preceding cab.
	# A vehicle's body keeps its physical length on every movement preset.
	var elbow := 94.0 + (22.4 + LevelTuning.gap(7.4) + float(LevelCatalog.VEHICLES.fuel_tanker.length)) / scale
	var quay := elbow + (68.5 + LevelTuning.gap(10.7) + float(LevelCatalog.VEHICLES.van.length)) / scale
	var pilot := quay - 36.3 / scale
	var wharf := pilot + 12.0 * long_hop / scale + (13.5 + LevelTuning.gap(14.5)) / scale
	b.cluster("elbow").at(elbow).speed(18) \
		.add("fuel_tanker", 2, 22.4 * back).leaves("road_end") \
		.add("carrier", 3).leaves("road_end")
	var loading := b.cluster("quay").at(quay + 22.0 / scale).speed(18) \
		.add("van", 3, 90.5 * back).leaves("road_end") \
		.add("flatbed", 2, 78 * back).leaves("road_end") \
		.add("van", 3, 70 * back).leaves("road_end") \
		.add("flatbed_crates", 2, 48 * back).cut_in(421, 3, 1.8).leaves("road_end")
	_join(loading.vehicles[3], "flatbed_crates", 16.5, 14 if express else 16)

	# The pier stays above the broken quay. Across the water, the shift
	# carrier and drum truck roll out of the loading yard.
	var pier := b.cluster("pier").at(wharf + 2.0).speed(18) \
		.add("tanker", 4, 15 * back + maxf(13.0, 13.5 * back)).leaves("brake") \
		.add("tanker", 4, 13.5 * back).leaves("swerve_off").add("van", 4).leaves("swerve_off")
	_join(pier.vehicles[2], "van", 24, 14)
	# The blade meets a creeping crate truck on the lower road just beyond the water.
	b.vehicle("loading_crates", "flatbed_crates", 2, 604.5, 0.9).leaves("brake")
	# At normal freight speed and short airtime, give the carrier a
	# head start so a runner can pass the crates and reach the clock van.
	var close_merge := not short_run and not express and long_hop < 0.1
	var shift := b.cluster("shift").at(622).speed(3) \
		.add("carrier", 3, 17.4 * back).speed_zone(679.5 if close_merge else 679.8, 980, 16).wreck_at(766, 1.8).leaves("tip") \
		.add("flatbed_crates", 2).speed_zone(695.0, 980, 16).wreck_at(758, 2.1).leaves("tip")
	# Road Rage takes the crates away. The drum shares the open deck, and the
	# jump to the van starts lower with a clear run along the bed.
	var drum_truck: LevelBuilder.FlowPart = shift.vehicles[1]
	drum_truck.on("brutal", {"kinds": ["flatbed"]}).on("extreme", {"kinds": ["flatbed"]})
	# The loaded flatbed is called into inspection. The clock van comes up
	# on the other side of the painted hatch and takes the open lane.
	var approach_speed := 4.0
	var outbound_speed := 15.0 if close_merge else 16.0
	var merge_time := 32.0
	var acceleration_time := LevelTuning.along(outbound_speed - approach_speed) / LevelSim.ACCEL
	# The speed zone triggers at the body centre. Put the nose of the
	# accelerating van one running double jump beyond the carrier.
	var merge_at := 771.0 if close_merge else 778.0
	var van_start := merge_at - approach_speed * merge_time - 0.5 * (outbound_speed - approach_speed) * acceleration_time
	var van_half := float(LevelCatalog.VEHICLES.van.length) * 0.5 / scale
	var speed_up := van_start + approach_speed * (merge_time - acceleration_time) - van_half
	b.vehicle("clock_van", "van", 3, van_start, approach_speed).speed_zone(speed_up, 1100, outbound_speed).leaves("tip").on("extreme", {"shift": 1.6})
	var clock_line := 810.4
	b.finish(clock_line)
	# Release the crossing just after the rear bumper of the last quay van clears it.
	var cross_clear := (371.0 - quay + (68.5 + float(LevelCatalog.VEHICLES.van.length)) / scale) / 18.0
	b.crossing("yard_crossing").at(371).lanes(1).warn(2.5).ride_out(40 if express else 24) \
		.traffic("yard_vans").lane(1).from("right").kinds(["van"]).speed(26).gaps([4]).count(1).first(cross_clear + (0.1 if express else 0.05)).every(0)
	# The crane takes the last two lanes before the water. From the pier the runner
	# sees the bulldozer below, then the wrecking ball sweeping across the pier itself.
	# Let the runner see the hit from the service pier, after the shift
	# trucks have cleared the back of the blade.
	b.hazard("yard_dozer", "bulldozer").at(645 if short_run else 657).lanes([2]).warn(1.8).starts_off() \
		.param("approach", 18.0).param("to", 597).param("shove", "off").param("side", "left")
	b.event("blade_call").at_time(17.1 if short_run else 18.35).hazard("yard_dozer", "fire")
	# Both lifts close on the leading truck as it reaches the jump to the
	# pier. Keep the warning tied to the approach even at different speeds.
	b.hazard("crane_drop", "drop").at(528).lanes([2, 3]).param("object", "container").param("crane", "over").warn(3.45) \
		.on("easy", {"warn": 3.75}).on("brutal", {"warn": 3.3})
	b.event("drop_call").when_vehicle_enters("quay_4", 462, 471).hazard("crane_drop", "fire")
	# Nine crossings, one every 2.2 s. The fifth takes the leading van
	# outward at 25.49 s on Faster. Both tankers can pass before the return.
	var swing_start := 15.8 if express else (15.5 if short_run else 15.59)
	b.hazard("wharf_ball", "wrecking_ball").at(652).lanes([4]).cycle(23.2, 19.8, swing_start).warn(2.3) \
		.param("road", "service_pier").param("chain", 8.6).param("reach", 6.25).param("passes", 9).param("side", "left") \
		.on("easy", {"warn": 3.0}).on("brutal", {"warn": 1.7})
	# Both scanners are already sweeping red on approach, including on
	# a quay restart. The fifth pass meets the carrier around 30.3 s.
	b.hazard("shift_laser", "laser").at(718).lanes([1, 2, 3]).cycle(30.0, 25.2, 18.3).warn(2.3) \
		.param("height", 4.2).param("thick", 0.5).param("mode", "sweep").param("arc", 24.0).param("passes", 9).param("side", "left") \
		.on("easy", {"warn": 2.8}).on("brutal", {"warn": 1.8})
	# Trigger the drum from its own truck so late and early arrivals see
	# the same warning before it rolls down the bed.
	b.hazard("drum_rack", "barrels").at(763).lanes([2]).warn(2.1).starts_off() \
		.param("roof", "shift").param("vehicle", 2).param("roll", "along").param("roll_speed", 3.4).param("kinds", ["oil"])
	b.event("drums_away").when_vehicle_enters("shift_2", 727, 735).hazard("drum_rack", "fire")
	# Pivot on the outside shoulder so the van can hop the near end of
	# the sweep. Keep the far end clear of the finish plane.
	b.hazard("clock_scanner", "laser").at(802).lanes([2, 3]).cycle(24.0, 19.5, 20.25).warn(2.3) \
		.param("height", 3.6).param("thick", 0.5).param("mode", "sweep").param("arc", 26.0).param("passes", 15) \
		.on("easy", {"warn": 2.8}) \
		.on("brutal", {"params": {"height": 3.6, "thick": 0.9, "mode": "sweep", "arc": 26.0, "passes": 15}})
	b.board("shift_board", 205, "EMPTY RETURN  /  TANKER LEFT")
	b.board("pier_board", 448, "CRANE DROP  /  PIER RIGHT")
	b.event("intro").at_start().narrate("w1.l1.intro.a")
	b.event("last").when_player_passes(clock_line - 65).music("last_stretch")
	b.event("finish_call").at_finish().narrate("w1.l1.finish.a")
	b.say("w1.l1.intro.a", "spectator", "Clock in, Twelve. Roofs only. The road is death.")
	b.say("w1.l1.finish.a", "spectator", "Clocked in. One run on the board.")

	# Save on the far side of the crossing. After a restart the loaded
	# truck is already closing on the pier, with time to make both jumps.
	var checkpoint_time := (371.0 - quay + 102 / scale) / 18.0
	b.section("quayside").at(quay + 18 * checkpoint_time - 33.0 / scale).time(checkpoint_time)
	b.start_on("quay", 4)
	b.coin_arc_on("bend_run", "elbow_1", 0, -11, -5, 4, 4.25, 0.55)
	b.coin_arc_on("slip", "pier_2", 0, -9, -2, 4, 4.35, 0.55)
	b.coin_arc_on("deck", "dispatch", 0, -3, 3, 3, 4.7)
	b.coin_on("bend", "elbow_1", 0, -2, 4.4)
	b.coin_arc_on("quay", "quay_2", 0, -2, 1, 3, 4.2)
	b.coin_arc_on("pilot", "pier_1", 0, -3, 1, 3, 4.2)
	b.coin_on("rear_grip", "shift_1", 0, -18.3, 1.8)
	b.coin_on("gate", "clock_van", 0, -1, 4.2)
	b.line("required", "safe").step(dispatch - 5, 3, "dispatch carrier").step(300, 2, "walkway inside the bend") \
		.step(453, 3, "right lane at the quay").step(531, 4, "service pier").step(674, 3, "land back on the wharf")
	b.line("coins", "fast").needs("Double jump from the deck shoulder").step(dispatch - 5, 3, "dispatch carrier") \
		.step(305, 2, "coin on the tanker walkway").step(453, 3, "quayside cab").step(531, 4, "catch the pier tanker") \
		.step(674, 3, "reach for the departing carrier's rear lip")
	b.moment("first_hop", 158, "teach", "Leave the dispatch carrier for the tanker before the empty return")
	b.moment("elbow", 304, "precision", "Use the narrow tanker walkway to reach the carrier on the bend")
	b.moment("yard_turn", 371, "turn", "The van crosses right to left. Follow the quay trucks round the ninety-degree corner")
	b.moment("broken_quay", lerpf(529.0, 500.0, long_hop), "signature", "Follow the van to the broken lip, then jump right above the water to the pier tanker")
	b.moment("pier_face", 653, "precision", "The ball takes the pier roof. Catch the rear lip of the carrier pulling away below")
	b.moment("shift_change", 774, "precision", "Leave the truck in the drum's lane and jump to the van still moving toward the finish")
	b.moment("clock_in", clock_line, "payoff", "Hop the clock scanner from the van and cross the lit finish")

# Start the driver farther ahead at loading speed. The gap keeps closing
# while the runner jumps the previous roofs. At join the bumpers have
# the designed clearance and the driver's speed matches the convoy.
func _join(truck: LevelBuilder.FlowPart, kind: String, join: float, approach: float) -> void:
	var increase := 18.0 - approach
	var ramp := LevelTuning.along(increase) / LevelSim.ACCEL
	var front := float(truck.f.front) / LevelTuning.traffic() + increase * (join - ramp * 0.5)
	var centre := front - 0.5 * float(LevelCatalog.vehicle(kind).length) / LevelTuning.traffic()
	truck.front(front).speed(approach).speed_zone(centre + approach * (join - ramp), 1200, 18)
