## Dispatch parks a blockade up the lift bridge. The last fuel cab falls
## left as a single outbound carrier leaves the raised quay on the right.
extends RefCounted

const PACE := 11.0
const APPROACH_SECONDS := 25.5
var marks := {}
var nose: float

func define(b: LevelBuilder) -> void:
	b.level("w1-08-last-exit", "Last Exit").world(1, 8).rules("build3")
	b.idea("Run up the blockade Dispatch sends at the lift and jump off the last truck.")
	b.look("night_port", "", "", "rain").music("w1").random_seed(108)
	var long_hop := LevelTuning.hop(LevelTuning.now()) >= 10.0
	# Route distances follow the main convoy. The new procession occupies the
	# dry dock in front of the start, and reaches the old quay at full speed.
	b.section("siding").at(40)
	nose = LevelTuning.along(40) - 7
	_merge(b, "marshal", "van", 4, 0, 0, PACE)
	b.start_on("marshal", 0)
	b.extreme_beam(320, [4, 5], 15.3, 3.95, "dry_dock")
	b.extreme_hold(3.3)
	_merge(b, "strap_deck", "carrier", 5, 4.2, 2.3, 7.0)
	_merge(b, "freight", "tanker", 4, 5.9, 5.6, 5.0)
	_merge(b, "cradle", "carrier", 5, 5.7, 9.0, 3.4)
	_merge(b, "drydock", "carrier", 4, 5.8, 12.7, 3.0)
	_merge(b, "sling", "tanker", 5, 5.3, 16.0, 3.0)
	_merge(b, "lock_crew", "carrier", 4, 5.4, 19.1, 2.5)
	_merge(b, "lock_shuttle", "carrier", 4, 5.5, 22.3, 2.5)
	var quay_start := nose + LevelTuning.gap(6.7) + 7
	var offset := (quay_start - LevelTuning.along(40.0)) / LevelTuning.traffic() + PACE * APPROACH_SECONDS
	var hinge := 405.0 + offset
	var far_bank := hinge + 22.0
	# Raise the receiving quay above the leaf so the carrier is visible while the fuel cab is still flashing.
	var to_hinge := 405.0 - 102.0 - deg_to_rad(54.0) * 111.0 - 70.0 - 69.0
	var dock_bend := deg_to_rad(53.0) * 111.0
	b.road().lanes(3).straight(80).arc(-53, 111, 3).straight(offset - 80 - dock_bend - 93, -4) \
		.straight(93, 1).straight(102).arc(54, 111).straight(70, 2).straight(69, 3.5) \
		.straight(to_hinge).straight(far_bank - hinge, 7.2).straight(16, 1).straight(144) \
		.upper("dry_dock", "right", 2, 1, offset + 49, [[1, 2.0], [130, 4.5], [offset - 80, 4.0 if long_hop else 5.0], [offset + 49, 1.5 if long_hop else 2.2]], 1.5).exit("customs", offset + 252, "left", 40).gap("lift", hinge, far_bank) \
		.lift("lift", hinge, far_bank - hinge, {"rate": 3, "deadline_angle": 40, "delay": 0.6, "lamps": 5, "booms": hinge - 20,
			"lanes": [1, 2, 3], "from": 0, "to": 205, "reroute_delay": 0.5, "speed": 33 if long_hop else 34, "water_from": hinge - 25, "water": 20,
			"easy": {"rate": 2.9}, "brutal": {"rate": 3.12, "from": 0, "speed": 33 if long_hop else 34}}) \
		.last_truck("blockade_2", 8.3 if long_hop else 8.8, {"fall": "left", "signal": 3.1 if long_hop else 1.8, "crest": 3, "brutal": {"at": 8.6 if long_hop else 9.1, "signal": 3.3 if long_hop else 2}}).receiver("outbound_cab")
	b.dress("port_approach").dress("container_yard", 120).dress("port_approach", offset + 139).dress("bridge_approach", offset + 268).dress("viaduct_water", hinge)
	b.stars(50 if long_hop else 48.9, 51.5 if long_hop else 49.8, 70).kill_depth(6)
	b.ranks(0, 7000, 12000, 17500)
	b.dare("take-coin", "Grab the last tanker’s rear coin", "last_truck_grip")
	# One port carrier takes the drop from the dry dock. Its ramp and deck
	# occupy the length of the old two-van relay before it peels into customs.
	nose = quay_start + LevelTuning.gap(2.5) + 7.0
	var quay_crane := (nose - 8.0) / LevelTuning.traffic() + PACE * (27.0 if long_hop else 24.4)
	var quay := b.vehicle("quay", "carrier", 3, nose / LevelTuning.traffic(), PACE).leaves("tip").take_exit("customs", 35)
	if not long_hop and LevelTuning.traffic() > 1.0:
		quay.on("easy", {"shift": -3.5})
	_pair(b, "container", 6.5, PACE, "tanker", 2, "van", 1).all_vehicles().leaves("brake")
	# One long customs deck spans the former pair of short vans. The pilot
	# stays within sight from its cab as the gantry drops.
	nose += LevelTuning.gap(6.6) + 14.0 + LevelTuning.gap(2.5)
	var authority_front := nose / LevelTuning.traffic()
	b.vehicle("authority", "carrier", 2, authority_front, PACE).leaves("brake")
	# The bridge pilot drives the marked clearance alone. Keep the outside
	# lane open so its narrow walkway is visible from the customs carrier.
	var clearance := LevelTuning.gap(6.65) + 7.0 + LevelTuning.gap(2.5) - LevelTuning.gap(3.8 if long_hop else 4.8)
	nose += clearance + float(LevelCatalog.vehicle("tanker").length)
	var pilot_kind := "carrier" if LevelTuning.traffic() <= 1.0 else "tanker"
	b.vehicle("bridge_pilot", pilot_kind, 2, nose / LevelTuning.traffic(), PACE).leaves("tip")
	nose += maxf(LevelTuning.gap(6.8 if long_hop else 5.8), 6.2) + float(LevelCatalog.vehicle("tanker").length)
	var fuel_front := nose
	if not long_hop and LevelTuning.traffic() > 1.0:
		fuel_front -= LevelTuning.gap(1.3)
	b.vehicle("bridge_fuel", "tanker", 1, fuel_front / LevelTuning.traffic(), PACE).leaves("brake")
	var blockade := _pair(b, "blockade", 6.9, PACE, "carrier", 2 if long_hop else 3, "fuel_tanker", 1)
	blockade.all_vehicles().leaves("tip")
	# Give the ramp time to line up with the fuel cab before the jump
	# peaks. A late cut can slide the ramp out from under a clean landing.
	var short_freight := not long_hop and LevelTuning.traffic() > 1.0
	var cut := 207 if short_freight else (228 if long_hop else 216)
	blockade.cut_in(offset + cut, 1, 1.5).only([1])
	# A low jump from the angled carrier can grip the back of the last tanker.
	b.coin_arc_on("siding", "freight", 0, -10, -3, 4, 4.3, 0.55)
	b.coin_arc_on("dry", "sling", 0, -9, -3, 3, 4.25, 0.55)
	b.coin_arc_on("quay_run", "container_1", 0, -9, -3, 3, 4.4, 0.55)
	b.coin_arc_on("lift_run", "bridge_fuel", 0, -10, -2, 4, 4.3, 0.55)
	b.coin_on("last_truck_grip", "blockade_2", 0, -13.45, 1.55)
	# Pickups (level rule: each opens a faster or riskier line; the safe line and three stars never need one).
	# A Freeze over the bridge fuel tanker: held, the quay scanner's sweep lets a runner ride its walkway past
	# the scanner instead of clearing it.
	b.pickup("p_freeze", "freeze", 611.0, 0.98, 4.5)
	# A Nitro on the rolling fuel cab: the last jump to the departing carrier lands further on, sooner.
	b.pickup("p_nitro", "nitro", 805.5, 1.12, 3.9)
	# Keep one blue roof in view across the water, a lane right of the fuel cab.
	var carrier_length := float(LevelCatalog.vehicle("carrier").length) / LevelTuning.traffic()
	var merge_point := carrier_length * 0.5 + 2.0 if LevelTuning.traffic() <= 1.0 else carrier_length + 5.2
	b.vehicle("outbound_cab", "carrier", 2, far_bank + carrier_length + 0.6, 3.2).parked().leaves("brake") \
		.speed_zone(far_bank + merge_point, far_bank + 145, 13)
	b.event("departure").when_player_passes(hinge - 16 if LevelTuning.traffic() <= 1.0 else hinge + 1).release("outbound_cab")
	var landing_run := 28.0 if long_hop else 23.0
	if LevelTuning.traffic() <= 1.0:
		# The lower bridge lip lets a jump clear the rear of the carrier. Put
		# the stripe at its cab so the final catch counts in this approach too.
		landing_run = 27.5
	b.finish(far_bank + landing_run)
	b.hazard("crane", "drop").at(quay_crane).lanes([3]).warn(2.0).param("object", "girder").param("crane", "side").on("easy", {"warn": 2.0})
	b.event("lower").when_player_passes(quay_crane - 30).hazard("crane", "fire")
	var scan_phase := fposmod((9.3 if long_hop else 8.55) + APPROACH_SECONDS, 16.0)
	# Leave a single jump to clear the angled ramp when the previous
	# catch is late. The warning, sweep duration and bridge clock stay fixed.
	var rush_phase := scan_phase + (1.4 if short_freight else 0.0)
	b.hazard("scanner", "laser").at(offset + 231).lanes([2]).cycle(16.0, 1.8, rush_phase).warn(1.7) \
		.param("mode", "sweep").param("side", "right").param("arc", 15.0).param("height", 3.97).param("thick", 0.78).on("easy", {"warn": 2.15 if short_freight else 1.9, "phase": scan_phase + (0.75 if short_freight else 0.0)}).on("brutal", {"warn": 1.55, "phase": scan_phase})
	# The last fuel cab used to be a free ride from the bend to the lift.
	# A low clearance beam requires a hop or a move back to the walkway,
	# with room to land and line up for the transfer to the far bank.
	b.hazard("bridge_clearance", "laser").at(hinge - 102).lanes([1]).cycle(60, 12, 34.8).warn(2.1) \
		.param("height", 3.85).param("thick", 0.4).on("easy", {"warn": 2.6}).on("brutal", {"warn": 1.8})
	b.board("bridge_board", offset + 99, "LIFT CLOSING")
	b.event("black").when_player_passes(offset + 278).show_text("bridge_board", "").music("blackout")
	b.event("reroute").when_player_passes(hinge - (120 if long_hop else 131)).raise("lift").narrate("story.w1.l8.reroute").music("last_stretch")
	b.event("intro").at_start().narrate("w1.l8.intro.a")
	b.event("done").at_finish().narrate("w1.l8.finish.a")
	b.say("w1.l8.intro.a", "spectator", "Last exit before the desert. Something's stacking up ahead.")
	b.say("story.w1.l8.reroute", "spectator", "Up the ramp. When the cab flashes, jump right to the blue deck.")
	b.say("w1.l8.finish.a", "spectator", "It closed that exit for you. It's never done that.")
	b.moment("crane_alley", quay_crane, "forced_move", "Leave the quay carrier for the tanker as the girder takes its roof")
	b.moment("laser", offset + 231, "timing", "Clear the tanker before the scanner sweeps its walkway")
	b.moment("blackout", offset + 278, "pressure", "The bridge notice dies and the trucks turn")
	b.moment("last_truck", hinge + 2, "signature", "Jump off the rolling fuel cab and catch the departing carrier")

	b.hazard("drum", "barrels").at(110).lanes([5]).warn(1.6) \
		.param("roof", "strap_deck").param("vehicle", 0).param("roll", "along").param("roll_speed", 3.5) \
		.param("kinds", ["explosive"]).starts_off()
	b.event("straps").when_player_passes(85).hazard("drum", "fire")
	b.hazard("yard_ball", "wrecking_ball").at(343).lanes([5]).param("road", "dry_dock").cycle(6.0, 1.1, 7.5).warn(1.8).param("side", "left").param("reach", 0.55).on("easy", {"phase": 7.8, "warn": 2.0}).on("brutal", {"phase": 7.8, "warn": 1.7})
	b.moment("loose_drum", 132, "forced_move", "Jump sideways before a drum rolls down the loading ramp")
	b.moment("yard_swing", 315, "timing", "Leave the outside carrier as the crane knocks it off the bend")
	b.board("yard_board", 70, "DRY DOCK / FREIGHT SIDING")
	b.section("dry_dock").at(float(marks.drydock) + PACE * 14.7 - 7).time(14.7)
	b.start_on("drydock", 0)
	# A fresh run at customs has no Flow. Start on the carrier, with a
	# pilot van alongside to link its ramp to the bridge convoy.
	var quay_time := APPROACH_SECONDS + (6.5 if short_freight else 3.5)
	if short_freight:
		var quay_at := authority_front + PACE * quay_time - 7.0
		b.section("quay").at(quay_at).time(quay_time)
		b.start_on("authority", 0)
		b.vehicle("pilot_van", "van", 1, quay_at + 19.0 / LevelTuning.traffic(), PACE).restart_only().leaves("brake")
	else:
		b.section("quay").at(float(marks.container_1) + PACE * quay_time - 4.0).time(quay_time)
		b.start_on("container", 1)

func _pair(b: LevelBuilder, id: String, gap: float, speed: float, rear: String, rear_lane: int, lead: String, lead_lane: int) -> LevelCluster.Part:
	nose += LevelTuning.gap(gap) + float(LevelCatalog.vehicle(rear).length)
	var stagger := float(LevelCatalog.vehicle(lead).length) + LevelTuning.gap(2.5)
	nose += stagger
	var group := b.cluster(id).at(nose / LevelTuning.traffic()).speed(speed)
	group.add(rear, rear_lane, stagger / LevelTuning.reach()).add(lead, lead_lane)
	marks[id + "_1"] = float(group.vehicles[0].f.front) / LevelTuning.traffic()
	b.coin_on(id + "_coin", id + "_1", 0, 0, 4.45)
	return group

## A dock truck rolls from its siding onto the running line. The nose is
## measured on that line. At join it and its neighbours share one speed.
func _align(truck: LevelBuilder.FlowPart, kind: String, join: float, approach: float) -> void:
	var increase := PACE - approach
	var accelerate := LevelTuning.along(increase) / LevelSim.ACCEL
	var front := float(truck.f.front) / LevelTuning.traffic() + increase * (join - accelerate * 0.5)
	var centre := front - 0.5 * float(LevelCatalog.vehicle(kind).length) / LevelTuning.traffic()
	truck.front(front).speed(approach).speed_zone(centre + approach * (join - accelerate), 1600, PACE)

func _merge(b: LevelBuilder, id: String, kind: String, lane: int, gap: float, join: float, approach: float) -> void:
	nose += LevelTuning.gap(gap) + float(LevelCatalog.vehicle(kind).length)
	var front := nose / LevelTuning.traffic()
	marks[id] = front
	var truck := b.vehicle(id, kind, lane, front, PACE).leaves("tip")
	if join > 0:
		_align(truck, kind, join, approach)
	if id in ["strap_deck", "drydock", "lock_shuttle"]:
		b.coin_on(id + "_tag", id, 0, -3, 4.6)
