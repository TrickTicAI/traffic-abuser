## Weigh in, cross the broken inspection deck and take the cash slip back to the green booth.
extends RefCounted

const PLAZA := 405.0
const FEED := 14.0
const PACE := 6.0
var front: float

func define(b: LevelBuilder) -> void:
	b.level("w1-05-toll", "Toll").world(1, 5).rules("build3")
	b.idea("Leave the cash exit, then jump from the rammed queue to the tanker leaving on green.")
	b.look("night_port", "", "", "wet").music("w1").random_seed(105)

	# The cash slip needs more road alongside the plaza for the longer Loose jumps.
	var long_jump := LevelReach.air_time(0) > 0.85
	var short_jump := LevelTuning.reach() / LevelTuning.traffic() < 0.85
	var fork := PLAZA + 68.75 + (72.0 + LevelTuning.gap(47.5)) / LevelTuning.traffic()
	# A weighbridge bends in off the pier. The inspection cut separates its
	# service traffic from the last stretch to the toll.
	var road := b.road().lanes(3).straight(62).arc(-48, 76, 2).straight(22).arc(56, 70, -2)
	var bends := deg_to_rad(48) * 76 + deg_to_rad(56) * 70 + deg_to_rad(44) * 82 + deg_to_rad(58) * 80
	road.straight(20).arc(-44, 82).straight(12).arc(58, 80).straight(PLAZA - 116 - bends)
	road.straight(58).arc(40, 96, -2).straight(18).arc(-38, 67, 3).arc(60, 52).straight(120) \
		.upper("cash", "right", 1, PLAZA + 65, fork, [[PLAZA + 65, 1.2], [PLAZA + 113, 1.8], [fork, 1.2]], 1.1) \
		.entry("service", PLAZA + 226, "left", 30).gap("inspection_cut", 304, 309, "water")
	b.dress("port_approach").dress("container_yard", 150).dress("viaduct_water", 300).dress("toll_plaza", PLAZA + 112)
	b.ranks(0, 6000, 10500, 15000)
	b.dare("take-coin", "Take the receipt on the toll van", "receipt")
	b.section("weighbridge").at(40)
	b.vehicle("manifest", "van", 2, 40, FEED).queue(95).leaves("tip")
	b.start_on("manifest", 0)
	b.extreme_beam(125, [1, 2], 3.3)
	b.extreme_hold(2.95)
	_dispatch(b, "weigher", "tanker", 1, 92, 168, 3.3)
	var marshal := _dispatch(b, "marshal", "carrier", 2, 143, 196 if long_jump else 202, 7.5).lane_change(169, 3, 1.3)
	_dispatch(b, "audit", "van", 2, 187, 224 if long_jump else 221, 11.8)
	if not long_jump:
		# The two van roofs give the shorter jump a level handoff at the scale.
		marshal.on("easy", {"kinds": ["van"]})
	# Start with a fixed scan on the broad roof, then repeat it on the
	# inspection van just before the cross traffic comes through.
	b.hazard("manifest_scan", "laser").at(64).lanes([2]).cycle(60, 6, 0).warn(1.1) \
		.param("height", 3.4).param("thick", 0.3)
	b.board("weight", 110, "WEIGH STATION   /   MERGE RIGHT")
	b.hazard("inspection_scanner", "laser").at(158).lanes([1]).cycle(12, 2.6, 6.2).warn(1.3) \
		.param("height", 3.55).param("thick", 0.5).starts_off()
	b.event("scan").when_player_passes(115).hazard("inspection_scanner", "on")
	b.hazard("audit_scan", "laser").at(186).lanes([2]).cycle(60, 9, 6).warn(1.6) \
		.param("height", 3.4).param("thick", 0.3)
	b.moment("weigh_out", 143, "forced_move", "Leave the tanker for the inspection deck under the scale scanner")

	b.crossing("collections").at(230).lanes(1).warn(1.6).traffic("cash_cab") \
		.from("left").kinds(["van"]).speed(12).first(12.5).count(1)
	# Brake clear of the van so the tanker cannot pull alongside again
	# under the sweep. Leave room for the shorter jump on Fastest.
	var change := _dispatch(b, "change", "tanker", 1, 231, 282 if short_jump else 276, 16.0, 0.0, 8.0).cut_in(236, 2, 1.3)
	change.on("easy", {"shift": -4.0 if long_jump else -3.0})
	_dispatch(b, "seal", "van", 2, 287, 348, 21.5, 0.0, 7.0)
	# Both scanners are live on approach. On Sunday Driver the first
	# only starts once the tanker has cleared the transfer.
	# They pivot on the left shoulder. The first crosses the
	# van after the cut-in. The second leaves the bank lane clear so a
	# rider can take the tanker early or wait on the carrier and jump late.
	b.hazard("seal_scan", "laser").at(285 if short_jump else 279).lanes([1, 2]).cycle(60, 12, 9.5).warn(1.7) \
		.param("height", 3.5).param("thick", 0.35).param("mode", "sweep").param("side", "left").param("arc", 28.0).param("passes", 3) \
		.on("easy", {"phase": 21.0, "active": 4.8, "params": {"height": 3.5, "thick": 0.35, "mode": "sweep", "side": "left", "arc": 28.0}})
	b.hazard("stamp_scan", "laser").at(362).lanes([1, 2]).cycle(60, 12, 17.5).warn(1.7) \
		.param("height", 4.0).param("thick", 0.45).param("mode", "sweep").param("side", "left").param("arc", 28.0).param("passes", 3)
	b.moment("collections", 243, "timing", "Cross the cash road to the tanker as the courier passes")
	_dispatch(b, "bank", "carrier", 3, 332, 402, 24.0, 20.5, 3.0, 1.5)
	_dispatch(b, "stamps", "tanker", 2, 373, 439, 30.5, 18.0).on("brutal", {"shift": 2})
	_dispatch(b, "meter", "tanker", 3, 409, PLAZA + 71, 34.0, 18.0)
	b.moment("inspection_cut", 304, "jump", "Clear the broken deck from the inspection van to the bank carrier")

	# Stage all the traffic before the player arrives. The front carrier moves
	# off first, leaving room to run onto the next pair.
	var pilot := _dispatch(b, "pilot", "van", 2, 432, PLAZA + 55, 36.6, 18.0)
	# On the longer jumps, let the pilot creep into position before the booth opens.
	if long_jump:
		pilot.on("brutal", {"front": 400, "speed": 1.8}).on("extreme", {"front": 400, "speed": 1.8})
	# Start the carrier creeping before the first possible landing.
	b.event("cash_call").at_time(35.5).release("cash")
	b.event("open_approach").at_time(38.2) \
		.release("paperwork").release("receipts") \
		.release("cash_exit").release("cash_lane").release("closed_1").release("closed_2") \
		.release("release")
	front = LevelTuning.along(PLAZA + 40)
	# The collections carrier takes both lines of traffic to the flatbed.
	var cash_at := _next("carrier", 10.5)
	var half_carrier := float(LevelCatalog.vehicle("carrier").length) * 0.5 / LevelTuning.traffic()
	b.vehicle("cash", "carrier", 2, cash_at, 0.5).parked() \
		.speed_zone(cash_at - half_carrier + 0.7, PLAZA + 150, PACE).queue(PLAZA + 119).leaves("brake")
	var load_at := _next("flatbed", 8.0)
	b.vehicle("paperwork", "flatbed", 2, load_at, PACE).parked().queue(PLAZA + 145).leaves("tip")
	b.hazard("paper_load", "barrels").at(PLAZA + 96).lanes([2]).warn(1.1) \
		.param("roof", "paperwork").param("vehicle", 0).param("roll", "along") \
		.param("kinds", ["explosive"]).param("roll_speed", 3.0).starts_off()
	b.event("spill").when_vehicle_enters("paperwork", load_at + 4, load_at + 13).hazard("paper_load", "fire")
	# Give a fresh plaza retry a step across to the cash slip at Flow 0.
	b.vehicle("receipts", "van", 3, load_at + 1.0, PACE).parked().queue(PLAZA + 141).leaves("brake")
	b.coin_arc_on("scale", "weigher", 0, -10, -3, 4, 4.25, 0.55)
	b.coin_arc_on("cut", "change", 0, -8, -2, 3, 4.35, 0.55)
	b.coin_arc_on("bank_run", "bank", 0, -9, -2, 4, 4.5, 0.55)
	b.coin_arc_on("seal_run", "stamps", 0, -9, -3, 3, 4.25, 0.55)
	b.coin_arc_on("green_run", "release", 0, -10, -3, 4, 4.35, 0.55)
	b.coin_on("receipt", "receipts", 0, -3, 3.55)

	# The cash customers stay on the single-lane slip as it swings away.
	# The closed queue is the nearest way back across its inside rail.
	b.vehicle("cash_exit", "van", 4, _next("van", 5.0) - 0.5, PACE).parked().leaves("tip")
	b.board("fault", PLAZA + 119, "< OPEN BOOTH    /    CASH EXIT >")
	b.vehicle("cash_lane", "van", 4, _next("van", 5.5) - 1.5, PACE).parked().leaves("tip")

	_next("van", 7.0)
	var rear := front
	# The ram takes both right-hand vans. Leave across its moving face to
	# reach the narrow tanker walkway one lane in.
	var stagger := 11.0 + LevelTuning.gap(2.6)
	var closed := b.cluster("closed").at((rear + stagger) / LevelTuning.traffic()).speed(PACE)
	front = rear + stagger
	var booth := front / LevelTuning.traffic() + PACE * 11.0 + 4.0
	closed.add("van", 3, stagger / LevelTuning.reach()).add("van", 3)
	var queue_stop := booth - minf(19.0, LevelTuning.gap(20.0) / LevelTuning.traffic())
	closed.all_vehicles().word("parked").word("queue", [queue_stop, "", {"gap": 7.0}]).leaves("brake")
	# The tanker creeps to the booth, then accelerates on the green.
	# Its rear walkway stays alongside the stopped queue through the ram warning.
	var tanker_length := float(LevelCatalog.vehicle("tanker").length) / LevelTuning.traffic()
	# A short flight covers less of the run to the booth. Start the
	# tanker further back and let the red vans catch up before the green.
	var green := 47.6 if short_jump else 44.0
	var release := b.vehicle("release", "tanker", 2, booth - (26.0 if short_jump else 21.0), 1.4).parked()
	release.speed_zone(booth - 6 - tanker_length * 0.5, booth + 45, PACE)
	release.queue(booth, "green", {"to_speed": 5.2}).leaves("tip")
	# A low catch on the departing tanker's rear face takes the fare.
	b.coin_on("last_fare", "release", 0, -13.45, 1.55)
	# Pickups (level rule: each opens a faster or riskier line; the safe line and three stars never need one).
	# A Freeze over the seal van in the queue: held while open, the seal sweep is passed standing, without
	# the hop or the wait for its passes.
	b.pickup("p_freeze", "freeze", 269.9, 1.97, 4.2)
	# A Shield over the cash slip's deck: one drum forgiven, a runner can ride the paperwork lane through
	# the rolling drums instead of taking the right-hand van.
	b.pickup("p_shield", "shield", 466.3, 2.24, 4.8)
	# The driver and the runner see the same green before the queue is rammed.
	# Keep it through the catch, including a late approach from the plaza.
	b.hazard("green", "booth_lamps").at(booth + 14).lanes([2]).cycle(60, 20, green).warn(1.5) \
		.on("easy", {"active": 23.0, "phase": 46.0 if short_jump else 43.0}) \
		.on("brutal", {"active": 17.0, "phase": 47.0 if short_jump else 44.0})
	b.hazard("queue_ram", "cluster_ram").at(booth - 15).lanes([3]).warn(1.4) \
		.param("cluster", "closed").param("side", "right" if long_jump else "left").param("shove", "off").param("push", 2.5).starts_off().on("brutal", {"warn": 1.35})
	b.event("ram_call").when_player_passes(booth - 37).hazard("queue_ram", "fire")
	b.hazard("canopy_load", "drop").at(booth + 18).lanes([3]).warn(2.2) \
		.param("object", "container").param("crane", "side")
	b.event("drop").when_vehicle_enters("closed_2", booth - 37, booth - 31).hazard("canopy_load", "fire")
	var catch_line := booth + LevelTuning.gap(8.0) / LevelTuning.traffic() - (5.5 if long_jump else 4.5)
	b.stars(55, 60, 74).finish(catch_line).kill_depth(4)
	b.event("intro").at_start().narrate("w1.l5.intro.a")
	b.event("lamp").when_player_passes(booth - 44).narrate("w1.l5.mid.01").music("last_stretch")
	b.event("done").at_finish().narrate("w1.l5.finish.a")
	b.say("w1.l5.intro.a", "spectator", "First they weigh you. Then they charge you.")
	b.say("w1.l5.mid.01", "spectator", "Red queue's going sideways. Catch the green!")
	b.say("w1.l5.finish.a", "spectator", "Nothing paid at the toll. That's piracy. I approve.")
	b.moment("cargo", PLAZA + 86, "forced_move", "Take the right-hand van as the drum sweeps the flatbed")
	b.moment("fork", PLAZA + 137, "forced_move", "Leave the cash slip across its inner rail")
	b.moment("release_jump", booth - 27, "signature", "Jump left from the red queue to the departing tanker")

	b.section("collections_office").at(107).time(5.0)
	b.start_on("weigher", 0)
	b.section("far_bank").at(347).time(26)
	b.start_on("bank", 0)
	b.section("plaza").at(413).time(32)
	b.start_on("pilot", 0)

## Each approach driver rolls slowly toward the scales, accelerates out of
## inspection, then brakes at the next queue. Park the far-bank traffic on its own deck
## before the crossing comes into view. Release it into the queue in order.
func _dispatch(b: LevelBuilder, id: String, kind: String, lane: int, at: float, stop: float,
		pickup: float, dispatch := 0.0, lead := 4.0, crawl := 3.5) -> LevelBuilder.FlowPart:
	var start := at - crawl * (pickup - dispatch)
	var truck := b.vehicle(id, kind, lane, start, crawl)
	if dispatch > 0.0:
		truck.parked()
		# Allow the main queue to accelerate out of its parked start. The
		# far-bank carrier creeps away separately after the crossing.
		var lead_time := 0.85 if id != "bank" else 0.0
		b.event(id + "_out").at_time(dispatch - lead_time).release(id)
	var half_length := float(LevelCatalog.vehicle(kind).length) * 0.5 / LevelTuning.traffic()
	truck.speed_zone(at - half_length - lead, stop + 30, FEED)
	truck.queue(stop, "", {"accel": 7.0}).leaves("brake")
	return truck

## Place the rear bumper one jump from the previous front. Chassis stay
## the same length on both presets while the jump distance changes.
func _next(kind: String, gap: float) -> float:
	front += LevelTuning.gap(gap) + float(LevelCatalog.vehicle(kind).length)
	return front / LevelTuning.traffic()
