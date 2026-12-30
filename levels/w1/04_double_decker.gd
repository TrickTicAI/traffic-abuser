## Climb to the elevated express. Catch the dock truck below as the express
## swings away, then haul freight across the dry dock on the opposite span.
extends RefCounted

const DOCK_PACE := 17.0
const SLING_TIME := 17.6
const RETURN_TIME := 31.8
const RETURN := 4  # The inside lane of the return span, to the right of the docks.
const UPPER := 0  # The inner lane of the elevated road on the left.

func _pitch(kind: String, clearance: float) -> float:
	return float(LevelCatalog.VEHICLES[kind].length) / LevelTuning.reach() + clearance

# A work truck moves slowly in the loading lane, then accelerates at the merge.
# 'front' is the station it would have started at travelling at dock speed.
# Delay the meeting by the distance gained while the runner is catching it.
func _merge_truck(b: LevelBuilder, id: String, kind: String, lane: int, front: float,
		approach: float, meet_time: float) -> LevelBuilder.FlowPart:
	var length := float(LevelCatalog.VEHICLES[kind].length) / LevelTuning.traffic()
	var delta := DOCK_PACE - approach
	var acceleration_time := LevelTuning.along(delta) / LevelSim.ACCEL
	var initial := front + delta * (meet_time - acceleration_time * 0.5)
	var mouth := initial + approach * (meet_time - acceleration_time) - length * 0.5
	return b.vehicle(id, kind, lane, initial, approach) \
		.speed_zone(mouth, 1600, DOCK_PACE)

func define(b: LevelBuilder) -> void:
	b.level("w1-04-double-decker", "Double Decker").world(1, 4).rules("build3")
	b.idea("Climb aboard the express, then jump to a cab a storey below")
	b.look("night_port").music("w1").random_seed(104)
	b.dress("port_approach").dress("viaduct_water", 180).dress("bridge_approach", 540)
	var airtime_delta := LevelReach.air_time(0.0) - 0.697
	var docks := 438.0 + 13.0 * 17.0 * airtime_delta
	var express_end := docks - 18.0
	# The long right bend keeps the yard clear of the departing left express.
	b.road().lanes(3).straight(170, 2).straight(170).arc(-31, 116) \
		.upper("express", "left", 1, 135, express_end, [[135, 0.55], [235, 0.9], [347, 4.8], [express_end, 5.8]], 2.8) \
		.exit("dock_exit", docks - 48, "right", 60, 4)
	b.stars(55, 58, 68)
	b.ranks(0, 8500, 14500, 20000)
	b.dare("coin-line", "Take 3 coins on the upper tanker", "high")
	b.section("lower_approach").at(40)
	var unit := LevelTuning.reach() / LevelTuning.traffic()
	var front := 40 + unit * _pitch("van", 2.8)
	b.cluster("approach").at(front).speed(17) \
		.add("van", 3, _pitch("van", 3.0)).leaves("brake") \
		.add("van", 2).leaves("brake")
	b.start_on("approach", 1)
	b.extreme_beam(110, [1, 2, 3], 1.8)
	front += unit * (_pitch("carrier", 6.5) + _pitch("van", 2.8))
	b.cluster("boarding").at(front).speed(17) \
		.add("carrier", 1, _pitch("van", 2.8)).leaves("tip") \
		.add("van", 1).leaves("brake")
	# One long deck at the boarding point. Its low rear ramp faces the carrier below.
	front += unit * _pitch("carrier", 6.5)
	b.vehicle("bridge", "carrier", UPPER, front, 17).leaves("tip")
	front += unit * (_pitch("van", 7) + _pitch("van", 2.8))
	b.cluster("inspection").at(front).speed(17) \
		.add("van", UPPER, _pitch("van", 2.8)).add("van", UPPER).all_vehicles().leaves("tip")
	front += unit * (_pitch("fuel_tanker", 7.1) + _pitch("van", 2.8))
	b.cluster("crown").at(front).speed(17) \
		.add("fuel_tanker", UPPER, _pitch("van", 2.8)).leaves("tip") \
		.add("van", UPPER).leaves("brake")
	# Aiming at the narrow centre of a dock tanker makes the descent a
	# precision jump even from six metres up on the Loose preset.
	var drop_mark := front + 17.0 * (15.0 + 8.0 * airtime_delta)
	# Start the sweep before the nose of the takeoff van reaches the crane.
	var crane_at := 372.3
	var swing_time := (crane_at - front) / 17.0 - 2.2
	front += unit * (_pitch("tanker", 8.0) + _pitch("van", 3.1))
	b.cluster("dock").at(front).speed(17) \
		.add("tanker", 1, _pitch("van", 3.1)).leaves("brake") \
		.add("van", 2).leaves("brake").on("easy", {"shift": -0.4}).on("brutal", {"shift": 0.3})

	b.hazard("lower_blade", "bulldozer").at(205).lanes([3]).warn(2.2).param("approach", 6.5) \
		.param("shove", "off").param("side", "right").param("to", 123).starts_off()
	b.event("blade_call").when_vehicle_enters("approach_1", 112, 124).hazard("lower_blade", "fire")
	b.hazard("lower_scanner", "laser").at(243).lanes([1, 2]).cycle(11.8, 1.3, 10.4) \
		.param("height", 2.9).param("mode", "pulse").warn(1.7)
	# The third swing follows the runner towards the dock. Dropping to the
	# tanker clears the weight as it reaches the inside of the upper road.
	b.hazard("crest_swing", "wrecking_ball").at(crane_at).lanes([UPPER]).cycle(5.0, 2.0, swing_time - 10.0) \
		.param("road", "express").param("side", "left").param("reach", 3.8).warn(2.1) \
		.on("easy", {"warn": 2.7}).on("brutal", {"warn": 1.5})
	b.board("dock_board", 284, "EXPRESS / LOWER DOCKS")
	b.event("intro").at_start().narrate("w1.l4.intro.a")
	b.event("end").at_finish().narrate("w1.l4.finish.a")
	b.say("w1.l4.intro.a", "spectator", "See the road above you? Carriers go up. So do you.")
	b.say("w1.l4.finish.a", "spectator", "Top deck, long jump. That one I felt in my knees.")
	b.coin_arc_on("high", "crown_1", 0, -10, -3, 4, 4.3, 0.55)
	b.coin_arc_on("return", "return_tank", 0, -11, -6, 3, 4.25, 0.55)
	b.coin_arc_on("launch", "ship_ramp", 0, -5, 1, 3, 4.5, 0.55)
	b.coin_on("ramp", "boarding_1", 0, -3, 4.5)
	b.coin_on("bridge", "bridge", 0, -1, 4.2)
	b.coin_arc_on("crest", "crown_2", 0, -1.5, 1.0, 3, 4.2, 0.4)
	b.coin_on("dock", "dock_1", 0, -2, 4.2)
	# Low on the tanker's rear face: catch it on the way down and climb onto the walkway.
	b.coin_on("dock_face", "dock_1", 0, -13.45, 1.55)
	b.moment("boarding", 169, "teach", "Board the upper road while it is still low")
	b.moment("under_the_swing", drop_mark, "signature", "Leave the express and catch the cab a storey below")
	b.moment("lower_dock", docks - 4, "payoff", "Catch the dock truck as the express swings away")

	# Both checkpoints sit four metres ahead of the roof centre
	# after the merge. These times keep a live arrival within reach even
	# at Fastest, where the same timing error spans more of the road.
	front += unit * _pitch("flatbed", 5.5)
	_merge_truck(b, "sling", "flatbed", 2, front, 12, 16.5).leaves("tip")
	var dock_checkpoint := front + DOCK_PACE * SLING_TIME - 3.0 / LevelTuning.traffic()
	var sling_mark := front + DOCK_PACE * (22.4 + 12.0 * airtime_delta)
	front += unit * _pitch("carrier", 6.0)
	_merge_truck(b, "yard_ramp", "carrier", 3, front, 12, 20.1).leaves("tip")
	var ramp_mark := front + DOCK_PACE * 24
	# The nose of the carrier enters the plume just as the road hooks right.
	# Keep the downstream stations fixed as the spacing of the approach changes.
	var nozzle := ramp_mark + DOCK_PACE * 0.45
	var run_in := nozzle - 340.0 - deg_to_rad(31.0) * 116.0
	var bend := deg_to_rad(16.0) * 130.0
	b.road().straight(run_in, -2).arc(-16, 130).straight(240 + deg_to_rad(8.0) * 700 - run_in - bend) \
		.straight(148, 2).arc(19, 225).straight(390, -1) \
		.updraft("port_pressure", nozzle, 3, 12.0)
	front += unit * _pitch("tanker", 4.0)
	_merge_truck(b, "return_tank", "tanker", RETURN, front, 12, 26.2).leaves("brake")
	var return_checkpoint := front + DOCK_PACE * RETURN_TIME - 2.5 / LevelTuning.traffic()
	front += unit * _pitch("van", 5.5)
	_merge_truck(b, "signal_van", "van", RETURN, front, 12, 31.6).leaves("brake")
	front += unit * _pitch("flatbed_crates", 6.5)
	_merge_truck(b, "span_load", "flatbed_crates", RETURN, front, 12, 34.9).leaves("tip")
	var roll_mark := front + DOCK_PACE * 32.8
	var lip := front + DOCK_PACE * 36.5
	# The low tanker waits on the far bank, just ahead of the upper load.
	front += unit * 3.5
	_merge_truck(b, "far_tank", "tanker", 3, front, 2, 40.1).leaves("brake")
	var far_mark := front + DOCK_PACE * 42.5
	b.hazard("dock_clearance", "laser").at(far_mark - DOCK_PACE * 1.9).lanes([3]).cycle(60, 6, 38).warn(2.0) \
		.param("height", 3.63).param("thick", 0.3).on("easy", {"warn": 2.4}).on("brutal", {"warn": 1.7})
	front += unit * _pitch("carrier", 5.6)
	_merge_truck(b, "ship_ramp", "carrier", 2, front, 2, 45.4).leaves("tip") \
		.on("brutal", {"shift": -1.5})
	# The launch carrier drives into the water. A slow deck on the far bank
	# puts the last roof change at the stripe.
	var quay_edge := front + DOCK_PACE * 48.4
	var across := quay_edge + LevelTuning.gap(7.5) / LevelTuning.traffic()
	var barge := across + float(LevelCatalog.vehicle("carrier").length) / LevelTuning.traffic()
	b.vehicle("barge", "carrier", 3, barge, 0.18).leaves("tip").on("brutal", {"shift": -2.0})
	var stripe := across + 13.0
	b.finish(stripe).finish_floor(-0.5)
	b.road().upper("return_span", "right", 1, ramp_mark - 48, far_mark - 15,
		[[ramp_mark - 48, 6.4], [ramp_mark + 70, 6.4], [ramp_mark + 160, 4.5],
		[lip, 4.2], [far_mark - 15, 5.5]], 2.6) \
		.gap("dry_dock", lip - 145, lip - 133).gap("open_berth", quay_edge, across, "water")
	b.section("sling_yard").at(dock_checkpoint).time(SLING_TIME)
	b.start_on("sling", 0)
	b.section("return_span").at(return_checkpoint).time(RETURN_TIME)
	b.start_on("return_tank", 0)
	b.hazard("sling_girder", "drop").at(sling_mark).lanes([2]).warn(2.1) \
		.param("object", "girder").param("crane", "side").starts_off()
	b.event("sling_release").when_vehicle_enters("sling", sling_mark - 35, sling_mark - 30).hazard("sling_girder", "fire")
	b.hazard("loose_drum", "barrels").at(roll_mark).lanes([RETURN]).warn(2.3) \
		.param("roof", "signal_van").param("vehicle", 0).param("roll", "across").param("side", "left").starts_off().on("brutal", {"warn": 3.3})
	b.event("drum_strap").when_player_passes(roll_mark - DOCK_PACE * 1.3).hazard("loose_drum", "fire")
	b.board("return_board", ramp_mark - 60, "AIR LIFT  /  STEER RIGHT")
	b.coin_on("span_lights", "return_tank", 0, -3.0, 4.3)
	b.coin_on("far_catch", "far_tank", 0, -2.5, 4.1)
	b.coin_on("berth_catch", "barge", 0, -8.5, 2.1)
	# Pickups (level rule: each opens a faster or riskier line; the safe line and three stars never need one).
	# A Shield over the express crown: one hit by the crest swing forgiven, a runner can stay on the express
	# past the crest instead of dropping a storey to the dock cab.
	b.pickup("p_shield", "shield", 281.2, -0.01, 7.0)
	# A Nitro on the yard ramp before the vent: the boost carries the vent leap further along the return
	# span, onto the high tanker sooner.
	b.pickup("p_nitro", "nitro", 595.4, 2.95, 4.8)
	b.moment("board_return", nozzle, "pressure", "Ride the vent and steer right to the high tanker")
	b.moment("over_dry_dock", lip, "pressure", "Carry the freight over the open dock and drop to the far bank")
	b.moment("berth_catch", quay_edge, "payoff", "Leave the ship ramp before it runs into the berth and land across the stripe")
	b.event("last").when_player_passes(stripe - 62).music("last_stretch")
