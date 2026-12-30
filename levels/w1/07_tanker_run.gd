## Fire follows the feed pipe through the refinery. The loaded tanker drops
## into its trench while the receiving carrier crawls up the opposite bank.
extends RefCounted

const PACE := 12.0
const YARD_PACE := 11.0
const FEEDER_TIME := 27.5
var nose: float

func define(b: LevelBuilder) -> void:
	b.level("w1-07-tanker-run", "Tanker Run").world(1, 7).rules("build3")
	b.idea("Leave the flashing tanker over the fuel trench before the fire reaches its load.")
	b.look("night_port", "", "", "wet").music("w1").random_seed(107)
	# The transfer spans the missing surface plus the part of the receiving
	# bed that has travelled away from the bank. Roof lengths stay in metres.
	b.section("pipe_rack").at(40)
	nose = LevelTuning.along(40)
	b.vehicle("shift_van", "van", 0, 40, YARD_PACE).leaves("tip")
	b.start_on("shift_van", 0)
	b.extreme_beam(213, [-1, 0], 11.05, 3.95, "pipe_rack", 0.9)
	b.extreme_hold(2.95)
	var service := _feeder(b, "service_ramp", "carrier", -1, 4.2, 2.3, 7.0)
	_feeder(b, "pipe_skid", "tanker", 0, 4.6, 5.6, 5.0)
	_feeder(b, "line_crew", "carrier", -1, 3.7, 9.0, 3.4)
	var shutoff := _feeder(b, "valve_platform", "carrier", 0, 4.2, 12.7, 3.0)
	var high_mark := shutoff + YARD_PACE * 14.8
	_feeder(b, "valve_crew", "tanker", -1, 4.2, 16.0, 3.0)
	_feeder(b, "drain_crew", "carrier", 0, 4.1, 19.1, 2.5)
	var yard := _feeder(b, "pump_lorry", "carrier", 0, 5.5, 22.3, 2.5)
	# The inspectors enter below the pipe rack as the rack crew reaches the end of the upper road.
	nose += LevelTuning.gap(5.5) - LevelTuning.along((PACE - YARD_PACE) * 24.5)
	var convoy_offset := (nose + 7) / LevelTuning.traffic() - 40
	var offset := convoy_offset + PACE * FEEDER_TIME
	var wide := LevelTuning.hop(LevelTuning.now()) >= 10.0
	var freight_speed := LevelTuning.traffic() > 1.0 and not wide
	var fast_freight := freight_speed and LevelTuning.traffic() > 1.25
	var refinery_length := 278.0 if freight_speed else 282.0
	var lip := refinery_length + offset
	var bank := lip + LevelTuning.gap(10.8 if freight_speed else 13.8) / LevelTuning.traffic()
	var refinery_straight := refinery_length - 27.0 - 88.0 - deg_to_rad(46.0) * 86.0 - deg_to_rad(42.0) * 84.0
	var rack_turn := 30.0 if freight_speed else 53.0
	var rack_straight := 104.0 if freight_speed else 80.0
	var inlet_bend := deg_to_rad(rack_turn) * 111.0
	# Keep the right shoulder clear between the merge and the unloading
	# exit so the escort can slide off the bend.
	b.road().lanes(3).straight(rack_straight).arc(-rack_turn, 111, 3).straight(offset - rack_straight - inlet_bend - 93, -4).straight(93, 1) \
		.straight(88).arc(-46, 86).straight(refinery_straight, 3) \
		.arc(42, 84, 2.0).straight(27, -6).straight(bank - lip).straight(22, 5).arc(-17, 108, 1.2).straight(165) \
		.upper("pipe_rack", "left", 2, 1, yard + YARD_PACE * 25.5 + 32,
			[[1, 2.0], [130, 2.8 if freight_speed else 4.5], [yard + YARD_PACE * 25.5 - 80, 4.0], [yard + YARD_PACE * 25.5 + 32, 1.7]], 1.6) \
		.entry("tank_farm", 96 + offset, "right", 60).gap("trench", lip, bank).exit("unload", lip + 84, "right", 37)
	b.dress("port_approach").dress("container_yard", 90).dress("port_approach", offset + 28).dress("container_yard", offset + 115).dress("viaduct_water", lip - 48)
	b.stars(50, 54, 70).kill_depth(6)
	b.ranks(0, 6000, 10500, 15000)
	b.dare("coin-line", "Take 3 fuel tanker coins before the trench", "flame")
	# The refinery convoy enters beyond the yard, in its original running order.
	nose += 14.0 + LevelTuning.gap(2.5)
	var inspector_front := nose / LevelTuning.traffic()
	var inspectors := b.vehicle("inspectors", "carrier", 1 if freight_speed else 2, inspector_front, PACE).leaves("brake")
	if freight_speed:
		inspectors.on("brutal", {"shift": 1})
		if fast_freight:
			# Leave stopping distance behind the receiving carrier.
			inspectors.speed_zone(lip - 60, lip + 4, 9.0)
	else:
		inspectors.speed_zone(lip - 110, lip + 4, 7.0)
	# The carrier runs beside the outlet lane from the start.
	nose += LevelTuning.gap(6.55) + 14.0 + LevelTuning.gap(2.5)
	b.vehicle("refinery_carrier", "carrier", 2, nose / LevelTuning.traffic(), PACE).leaves("tip")
	var pump_crew := _pair(b, "pumps", 7.5 if wide else 6.6, PACE, "tanker", 1, "van", 2).all_vehicles().leaves("tip")
	if freight_speed:
		pump_crew.speed_zone(lip - 24, lip + 8, 9.5).only([1])
	# The loaded tanker holds the middle lane until the broken rails.
	var outlet := _pair(b, "outlet", 7.0 if wide else 6.0, PACE, "fuel_tanker", 2, "van", 3 if freight_speed else 1)
	outlet.all_vehicles().leaves("road_end")
	outlet.speed_zone(lip - 20, lip + 5, 14.0 if wide else 15.0).only([1])
	# Leave the sliding escort for the left ramp. Cross to the right deck
	# while it brakes, then jump back to the tanker passing between them.
	# At higher speeds the left ramp runs on to cover a later crossing.
	if freight_speed:
		outlet.slide_wide(lip - 72, 1.8, 1).only([2])
		var carrier_length := float(LevelCatalog.vehicle("carrier").length)
		nose += LevelTuning.gap(5.5) + carrier_length
		b.vehicle("return_ramp", "carrier", 1, nose / LevelTuning.traffic(), PACE).leaves("tip") \
			.speed_zone(lip - (23 if fast_freight else 51), lip, 4.0)
		nose += LevelTuning.gap(3.5) + carrier_length
		b.vehicle("return_deck", "carrier", 3, nose / LevelTuning.traffic(), PACE).leaves("tip") \
			.speed_zone(lip - (44 if fast_freight else 52), lip, 3.0)
	else:
		outlet.speed_zone(lip - 28, lip + 10, 7.0 if wide else 10.0).only([2])
	# The blue carrier takes the inside line across the broken rails. Its
	# tail points toward the tanker while its cab climbs the opposite bank.
	nose = LevelTuning.along(bank)
	var receivers := _pair(b, "unload", 0.4, 0.35, "carrier", 1, "van", 2)
	receivers.all_vehicles().word("parked").leaves("tip")
	var unloading := b.event("unloading_shift").at_time(FEEDER_TIME).release("unload_1").release("unload_2")
	nose += LevelTuning.gap(6.6) + 14.0 + LevelTuning.gap(2.5)
	# Leave room for a diagonal jump from the van even on the later
	# arrival after collecting the fuel coins. Keep the finish fixed.
	var haulage := nose - (1.5 if freight_speed else 0.0)
	b.vehicle("haulage_deck", "carrier", 3, haulage / LevelTuning.traffic(), 0.35).parked().leaves("tip")
	unloading.release("haulage_deck")
	b.coin_arc_on("pipe", "pipe_skid", 0, -10, -3, 4, 4.3, 0.55)
	b.coin_arc_on("valve", "valve_crew", 0, -10, -3, 4, 4.25, 0.55)
	b.coin_arc_on("pressure", "pumps_1", 0, -10, -3, 4, 4.35, 0.55)
	b.coin_arc_on("flame", "outlet_1", 0, -9, -1, 4, 4.4, 0.55)
	b.coin_on("unload_grip", "haulage_deck", 0, -7, 2.5)
	# Pickups (level rule: each opens a faster or riskier line; the safe line and three stars never need one).
	# A Freeze on the valve platform: held, the crane weight lets a runner stay on the pipe rack past the
	# shutoff instead of leaving it.
	b.pickup("p_freeze", "freeze", 261.1, -0.06, 8.3)
	# A Nitro over the strobing outlet tanker: the leap off it as it falls lands further on, sooner.
	b.pickup("p_nitro", "nitro", 689.1, 2.23, 3.9)
	# The stripe is just beyond the cab of the last truck as the run begins.
	b.finish((nose + 4.0) / LevelTuning.traffic())
	# On the shorter freight jump allow one more landing correction
	# between the pumps and the fuel walkway before the flame arrives.
	b.hazard("fire", "fire_front").at(offset + 116).all_lanes().warn(2.2).param("front_speed", 14).param("behind", 64 if freight_speed else 52) \
		.param("arm", 29).param("to", lip - 4).on("easy", {"params": {"behind": 65}}).on("brutal", {"params": {"behind": 61, "front_speed": 17, "arm": 29}})
	b.event("ignite").when_player_passes(offset + 116).hazard("fire", "fire").music("last_stretch")
	# The pump van sheds its drum across the landing. A diagonal to the
	# inside outlet van stays clear and leads back onto the fuel tanker.
	b.hazard("drum_spill", "barrels").at(offset + 180).lanes([2]).warn(1.65) \
		.param("roof", "pumps").param("vehicle", 2).param("roll", "across").param("side", "left") \
		.param("kinds", ["explosive"]).param("roll_speed", 2.0).starts_off()
	b.event("straps").when_player_passes(offset + 141).hazard("drum_spill", "fire")
	b.hazard("last_fuse", "tanker_blast").at(lip - 3).lanes([2]).param("flow", "outlet_1").warn(2.3)
	b.event("flash").when_vehicle_enters("outlet_1", lip - 21, lip - 12).hazard("last_fuse", "fire")
	b.board("hazmat", offset + 135, "RAMP LEFT  /  CROSS RIGHT" if freight_speed else "HAZMAT ROUTE / TANK FARM")
	b.event("intro").at_start().narrate("w1.l7.intro.a")
	b.event("last_strobe").when_player_passes(lip - 40).narrate("w1.l7.mid.01")
	b.event("done").at_finish().narrate("w1.l7.finish.a")
	b.say("w1.l7.intro.a", "spectator", "Hear that crack? It's following the fuel line.")
	b.say("w1.l7.mid.01", "spectator", "See the carrier across the cut? Leave before the flash.")
	b.say("w1.l7.finish.a", "spectator", "Still got eyebrows? Good.")
	b.moment("strobe", offset + 136, "pressure", "The fire chases the tankers into the trench")
	b.moment("drums", offset + 169, "forced_move", "Cross as loose cargo rolls through the pump lane")
	b.moment("last_strobe", lip - 12, "signature", "Leap off the fuel walkway as the tanker falls and catch the receiving carrier")

	b.board("pipe_board", service + 8, "PIPE RACK  /  SHUTOFF ABOVE")
	# At base speed the returning weight must clear the inner lane.
	var lift_phase := 8.0 if LevelTuning.traffic() == 1.0 else 7.8
	b.hazard("valve_lift", "wrecking_ball").at(high_mark + 36).lanes([-1]).warn(1.8) \
		.param("road", "pipe_rack").param("side", "right").param("reach", 0.55).cycle(6.0, 1.1, lift_phase).on("easy", {"warn": 2.2}).on("brutal", {"warn": 1.65})
	b.coin_on("valve_handle", "valve_platform", 0, -8.0, 4.3)
	b.moment("rack", service + 68, "forced_move", "Take the inspection ramp up onto the pipe rack")
	b.moment("bleed_valve", high_mark + 36, "timing", "Leave the pipe rack as the crane weight swings across the shutoff")
	var shutoff_time := 14.2 if wide else 14.8
	b.section("shutoff").at(shutoff + YARD_PACE * shutoff_time - 6).time(shutoff_time)
	b.start_on("valve_platform", 0)
	# Keep late arrivals on the inspectors' deck as the upper road ends.
	var yard_inset := 4.0 if fast_freight else 7.0
	b.section("pump_yard").at(inspector_front + PACE * 29.0 - yard_inset).time(29.0)
	b.start_on("inspectors", 0)

## Crews approach from their work stations, then accelerate to the refinery convoy speed.
func _feeder(b: LevelBuilder, id: String, kind: String, lane: int, gap: float, meet: float, approach: float) -> float:
	var length := float(LevelCatalog.vehicle(kind).length)
	nose += LevelTuning.gap(gap) + length
	var front := nose / LevelTuning.traffic()
	var gain := YARD_PACE - approach
	var acceleration := LevelTuning.along(gain) / LevelSim.ACCEL
	var initial := front + gain * (meet - acceleration * 0.5)
	var centre := initial - 0.5 * length / LevelTuning.traffic()
	b.vehicle(id, kind, lane, initial, approach).speed_zone(centre + approach * (meet - acceleration), 1600, YARD_PACE).leaves("tip")
	return front

func _pair(b: LevelBuilder, id: String, gap: float, speed: float, rear: String, rear_lane: int, lead: String, lead_lane: int) -> LevelCluster.Part:
	nose += LevelTuning.gap(gap) + float(LevelCatalog.vehicle(rear).length)
	var stagger := float(LevelCatalog.vehicle(lead).length) + LevelTuning.gap(2.5)
	nose += stagger
	var group := b.cluster(id).at(nose / LevelTuning.traffic()).speed(speed)
	group.add(rear, rear_lane, stagger / LevelTuning.reach()).add(lead, lead_lane)
	if id != "outlet":
		b.coin_on(id + "_coin", id + "_1", 0, 0, 4.45)
	return group
