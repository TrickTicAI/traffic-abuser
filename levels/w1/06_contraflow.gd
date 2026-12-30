## Road crews are painting a reversed lane. Each machine takes a roof off
## the runner's line. The inspection van leads into a temporary crossover above the resurfacing works.
extends RefCounted

const PACE := 10.0
const QUEUE_RUN := PACE * 12.5
## Forward edge in world metres, including the preset-scaled gaps.
var nose: float

func define(b: LevelBuilder) -> void:
	b.level("w1-06-contraflow", "Contraflow").world(1, 6).rules("build3")
	b.idea("Follow the blade to the cones, jump behind the wrong-way cab and escape the falling rail van.")
	b.look("night_port", "", "", "wet").music("w1").random_seed(106)
	b.road().lanes(4).straight(85).arc(-44, 100, 2).straight(42).arc(35, 99, -1).straight(170).arc(-55, 95, 3).straight(185, -2).arc(54, 92, 2).straight(395) \
		.entry("works", 16, "right", 18).exit("crew_exit", 295, "right", 24)
	b.dress("port_approach").dress("container_yard", 85).dress("viaduct_water", 182)
	b.ranks(0, 6000, 10000, 14500)
	b.dare("coin-line", "Take 3 coins on the crossover spreader", "cross_run")
	b.section("markings").at(40)

	nose = LevelTuning.along(40)
	b.vehicle("paint", "van", 4, 40, PACE).queue(40 + QUEUE_RUN).leaves("brake")
	b.start_on("paint", 0)
	b.extreme_beam(94, [3, 4], 1.8)
	b.extreme_hold(3.1)
	var striping_crew := _next("carrier", 6.4)
	b.vehicle("striper", "carrier", 3, striping_crew, PACE).queue(striping_crew + QUEUE_RUN).leaves("tip")
	_crew_van(b, "flagger", 3, 6.6).leaves("brake")

	# The outside work van meets the blade. One roof remains on the bend.
	var work_start := _next("van", 6.8)
	b.vehicle("work_van", "van", 4, work_start, PACE).leaves("brake")
	b.vehicle("barrier", "van", 3, work_start - 1.5, PACE).queue(work_start + QUEUE_RUN + 0.5).leaves("brake")
	var blade_at := work_start + PACE * 6.9
	b.hazard("blade", "bulldozer").at(blade_at).lanes([4]).warn(1.7) \
		.param("approach", 6).param("to", blade_at - 14).param("side", "right").param("shove", "off").starts_off()
	b.event("blade_call").when_player_passes(blade_at - 49).hazard("blade", "fire")

	var cutoff := _next("van", 6.8)
	var cross := cutoff + PACE * 9.0
	b.vehicle("sweep", "van", 3, cutoff, PACE).queue(cutoff + QUEUE_RUN + 7).leaves("tip")
	# The cab starts in the runner's lane and jinks left of the cones.
	# The only forward roof beyond its crash is on the other side.
	b.flow("wrong_way").lane(3).kinds(["van"]).speed(-13).front(cross + 18 + 13 * 8.2).count(1)
	b.hazard("intrusion", "head_on").at(cross + 18).lanes([3]).param("to_lane", 2).param("jink", 0.50).warn(2) \
		.on("easy", {"warn": 2.5}).on("brutal", {"warn": 1.7})
	b.event("miss").at_start().hazard("intrusion", "fire")
	var median := _next("tanker", 4.0 if LevelTuning.traffic() <= 1.0 else 7.0)
	b.vehicle("median", "tanker", 1, median, PACE).queue(median + QUEUE_RUN + 8).leaves("brake")
	b.coin_arc_on("paint_run", "striper", 0, -8, -1, 3, 4.5, 0.55)
	b.coin_arc_on("wake_run", "median", 0, -11, -4, 3, 4.25, 0.55)
	b.coin_arc_on("cement", "mixer", 0, -10, -3, 3, 4.3, 0.55)
	b.coin_arc_on("cross_run", "spreader", 0, -9, -2, 4, 4.45, 0.55)
	b.coin_on("wake", "median", 0, -1.0, 3.7)

	# The ball sweeps the rail van outward while the inspection van leaves
	# its stop one lane in. The finish cuts across its departing roof.
	var wide := LevelTuning.hop(LevelTuning.now()) >= 10.0
	var freight_speed := not wide and LevelTuning.traffic() > 1.0
	var rail_van := _next("van", 4.0 if LevelTuning.traffic() <= 1.0 else 6.8)
	var rail := rail_van + QUEUE_RUN - (4.0 if wide else 0.0)
	if freight_speed:
		# Carry late arrivals beyond the crane so they can still reach
		# inspection after the ball has knocked the mixer away.
		b.vehicle("rail_van", "van", 1, rail_van - 5, PACE).queue(rail + 36).leaves("tip")
	# Keep the swing on the arriving vehicle. The difficulties vary warning time.
	b.hazard("ball", "wrecking_ball").at(rail - 1).lanes([1]).cycle(4.5, 0.9, 8.55).warn(1.7).param("side", "right" if LevelTuning.traffic() <= 1.0 else "left") \
		.on("easy", {"warn": 2.2}).on("brutal", {"warn": 1.35})
	b.vehicle("inspection", "van", 2, rail + (9 if wide else 7), 4.5).parked().speed_zone(rail + 9, rail + 800, PACE).leaves("tip")
	# A short diagonal can catch the inspection van's rear face below the roof.
	b.coin_on("inspection_tag", "inspection", 0, -7.45, 1.5)
	b.event("depart").at_time(12.5 if wide or freight_speed else 13.8).release("inspection")

	# The inspection van brings the runner to the inner lane. Fresh crews
	# converge on it from the resurfacing site and the raised crossover.
	nose = LevelTuning.along(rail + 9 - PACE * 15 - (15.0 if freight_speed else 0.0))
	_works_truck(b, "mixer", "tanker", 1, 3.5, 16.4, 6.5)
	var loader := _works_truck(b, "cone_loader", "carrier", 1, 3.6, 20.0, 4.0)
	var deck := _works_truck(b, "crossover_deck", "carrier", 0, 3.1, 25.0, 5.2)
	var spreader := _works_truck(b, "spreader", "carrier", 0, 3.8, 28.5, 4.6)
	var long_hop := wide or freight_speed
	var barrier := _works_truck(b, "barrier_lorry", "van" if long_hop else "carrier", 1, 2.6 if long_hop else 4.1, 32.4, 5.2)
	var tanker := _works_truck(b, "seal_coat", "carrier" if wide else "tanker", 2 if wide else 1, 3.6, 36.0, 5.2)
	var plates := _works_truck(b, "steel_plates", "carrier", 2, 4.0 if freight_speed else 4.3, 38.6 if freight_speed else 40.2, 4.7)
	var pilot := _works_truck(b, "convoy_pilot", "van", 2, 3.4, 44.3, 5.5)
	var crossover := deck + PACE * 25 - 40
	var drop := tanker + PACE * 37.5
	b.road().upper("contra_lane", "left", 1, crossover, drop + 60,
		[[crossover, 0.45], [crossover + 55, 1.0], [drop - 40, 3.6], [drop + 60, 2.0]], 1.5)
	b.dress("bridge_approach", crossover).dress("container_yard", drop + 30)
	b.board("divider", crossover - 45, "TEMPORARY CROSSOVER  /  KEEP LEFT")
	b.hazard("paving_load", "barrels").at(spreader + PACE * 31.2).lanes([0]).warn(1.65) \
		.param("roof", "spreader").param("vehicle", 0).param("roll", "across").param("side", "right").param("roll_speed", 2.0).starts_off()
	b.event("paving_strap").when_player_passes(spreader + PACE * 31.3).hazard("paving_load", "fire")
	# The full exit approach must begin after the raised lane has peeled
	# away. Its 120 m approach and the separation are in world metres.
	var exit_at := drop + 60 + (LevelSim.EXIT_APPROACH + 72.0) / LevelTuning.traffic()
	b.road().exit("tar_plant", exit_at, "left", 38, 5)
	b.board("resurface", barrier + PACE * 34.5, "TANKER LEFT  /  JUMP RIGHT")
	b.coin_arc_on("plates", "steel_plates", 0, -11, -3, 3, 3.1, 1.8)
	b.coin_on("divider_grab", "crossover_deck", 0, -9, 2.7)
	b.hazard("pilot_gate", "laser").at(pilot + PACE * 45.8).lanes([2]).cycle(60, 6, 43).warn(1.9) \
		.param("height", 3.85).param("thick", 0.4).on("easy", {"warn": 2.4}).on("brutal", {"warn": 1.7}) \
		.on("extreme", {"at": pilot + PACE * 45.3})
	b.coin_on("convoy_pass", "convoy_pilot", 0, -3.5, 3.6)
	# Pickups (level rule: each opens a faster or riskier line; the safe line and three stars never need one).
	# A Shield over the mixer: one hit by the ball forgiven, a runner can stay on the mixer through the swing
	# instead of leaving it for the inspection van.
	b.pickup("p_shield", "shield", 217.0, 0.96, 4.5)
	# A Coin Magnet on the crossover deck: the spreader's coin line and the divider grab come to a runner who
	# goes straight on over the median.
	b.pickup("p_magnet", "coin_magnet", 377.6, -0.17, 5.5)
	b.moment("cross_over", crossover + 60, "forced_move", "Climb from the cone loader onto the lane above the median")
	b.moment("spilled_tarmac", spreader + PACE * 31.2, "pressure", "Leave the spreader before its loose cargo rolls down the deck")
	b.moment("join_pilot", plates + PACE * 46.6, "jump", "Leave the works convoy for the pilot in the reopened lanes")
	b.stars(51, 54, 71).finish(pilot + PACE * (47.6 if wide else 48.0)).kill_depth(5)
	b.board("cone_board", 112, "CONTRAFLOW  /  LANE REVERSAL")
	b.event("intro").at_start().narrate("w1.l6.intro.a")
	b.event("headlights").when_player_passes(cross - 35).narrate("w1.l6.intro.b")
	b.event("last").when_player_passes(plates + PACE * 42.7).music("last_stretch")
	b.event("done").at_finish().narrate("w1.l6.finish.b")
	b.say("w1.l6.intro.a", "spectator", "They're clearing the outside lane.")
	b.say("w1.l6.intro.b", "spectator", "He's missed the cones. Behind him, now.")
	b.say("w1.l6.finish.b", "spectator", "Wrong way, right result.")
	b.moment("blade_line", blade_at, "forced_move", "The blade takes the van directly ahead")
	b.moment("thread", cross, "signature", "Cross behind the wrong-way cab onto the median tanker")
	b.moment("clear_ball", rail - 1, "timing", "Jump from the rail crew as the ball takes its roof")

	b.section("inside_median").at(loader + PACE * 20.8 - 6).time(20.8)
	b.start_on("cone_loader", 0)
	b.section("barrier_train").at(barrier + PACE * 36 - 6).time(36)
	b.start_on("barrier_lorry", 0)

## A road crew accelerates from its station into the moving convoy. Set the
## bumper distance in the convoy first, then project back along its approach.
func _works_truck(b: LevelBuilder, id: String, kind: String, lane: int, gap: float, meet: float, approach: float) -> float:
	var front := _next(kind, gap)
	var gain := PACE - approach
	var acceleration := LevelTuning.along(gain) / LevelSim.ACCEL
	var initial := front + gain * (meet - acceleration * 0.5)
	var centre := initial - float(LevelCatalog.vehicle(kind).length) / (2.0 * LevelTuning.traffic())
	var truck := b.vehicle(id, kind, lane, initial, approach).speed_zone(centre + approach * (meet - acceleration), 1600, PACE)
	if id == "seal_coat":
		truck.take_exit("tar_plant", 24)
	truck.leaves("tip")
	return front

func _next(kind: String, gap: float) -> float:
	nose += LevelTuning.gap(gap) + float(LevelCatalog.vehicle(kind).length)
	return nose / LevelTuning.traffic()

func _crew_van(b: LevelBuilder, id: String, lane: int, gap: float) -> LevelBuilder.FlowPart:
	var start := _next("van", gap)
	return b.vehicle(id, "van", lane, start, PACE).queue(start + QUEUE_RUN)
