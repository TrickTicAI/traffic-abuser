## Two rules the hand-built First Run found missing on the plan:
## a hop is checked against the hulls between take-off and landing, not only
## at its two ends, and a brake wave must not use up the convoy's gaps.
extends "res://tests/level/check.gd"

func _initialize() -> void:
	var flatbed := {"kind": "flatbed", "s": 0.0, "side": 0.0, "v": 18.0}
	var ahead := {"kind": "flatbed", "s": 17.0, "side": 0.0, "v": 18.0}        # 3 m bumper to bumper
	var beside := {"kind": "flatbed", "s": 3.0, "side": 3.6, "v": 18.0}
	var deck := 0
	var cab := 1
	ok(float(LevelCatalog.VEHICLES.flatbed.tops[deck][2]) < float(LevelCatalog.VEHICLES.flatbed.tops[cab][2]), "the flatbed's first top is its deck, the second its cab roof")
	ok(LevelReach.hull_top("flatbed") > 3.4, "the flatbed's headboard stands above its cab roof (%.2f m)" % LevelReach.hull_top("flatbed"))
	ok(LevelReach.tops_from("flatbed", deck, 10.0, false) == [deck], "from the deck a single jump does not get over the headboard onto the cab")
	ok(LevelReach.tops_from("flatbed", deck, 10.0, true).has(cab), "a double jump does")
	ok(LevelReach.tops_from("flatbed", cab, 10.0, false).has(deck), "from the cab the deck is one hop back")
	var w := LevelReach.transfer(flatbed, ahead, 10.0, false, 1.0, 0.3, deck)
	ok(not bool(w.ok), "deck to the deck of the flatbed 3 m ahead is not a single jump: its own cab and headboard are in the way")
	w = LevelReach.transfer(flatbed, ahead, 10.0, true, 1.0, 0.3, deck)
	ok(bool(w.ok), "with the double jump it is in reach")
	w = LevelReach.transfer(flatbed, ahead, 10.0, false, 1.0, 0.3, cab)
	ok(bool(w.ok) and w.needs == "jump", "from the cab roof it is a single jump down")
	w = LevelReach.transfer(flatbed, beside, 10.0, false, 1.0, 0.3, deck)
	ok(bool(w.ok) and w.needs == "jump", "deck to a deck in the next lane is a single jump (nothing between them)")
	# The flight itself: straight ahead off the deck meets the headboard; from the cab roof it is clear.
	var tops: Array = LevelCatalog.VEHICLES.flatbed.tops
	var air := LevelReach.air_time(0.0)
	ok(not LevelReach.flight_clear("flatbed", "flatbed", tops[deck], tops[deck], 3.7, 0.0, 10.3, 0.0, 17.0, 0.0, 0.0, air, false), "a single jump forward off the front of the deck hits the headboard")
	ok(LevelReach.flight_clear("flatbed", "flatbed", tops[cab], tops[deck], 6.1, 0.0, 10.3, 0.0, 17.0, 0.0, 0.0, LevelReach.air_time(-1.5), false), "the same landing from the cab roof is clear")
	near(LevelReach.arc_height(LevelCatalog.JUMP_SPEED / LevelCatalog.GRAVITY_UP, false), 1.92, 0.01, "a single jump tops out 1.92 m up")
	near(LevelReach.arc_height(air, false), 0.0, 0.001, "and is back at its take-off height after its air time")
	# Vans roof to roof are as before.
	var van := {"kind": "van", "s": 0.0, "side": 0.0, "v": 20.0}
	var van2 := {"kind": "van", "s": 11.0, "side": 0.0, "v": 20.0}
	w = LevelReach.transfer(van, van2, 10.0, false, 1.0, 0.3, 0)
	ok(bool(w.ok) and w.needs == "jump" and absf(float(w.slack) - 1.84) < 0.02, "van to van 4 m ahead: a single jump with 1.84 m to spare, as before")
	# A van's roof onto a wall: up beside it is in the way unless the take-off is far enough back.
	w = LevelReach.transfer(van, {"kind": "flatbed", "s": 13.5, "side": 0.0, "v": 20.0}, 10.0, false, 1.0, 0.3, 0)
	ok(bool(w.ok) and int(w.to_index) == deck, "van down onto the deck of a flatbed 3 m ahead: a single jump")

	# The safe line of a level that is only decks nose to tail needs the double jump.
	var b := LevelBuilder.new()
	b.level("decks", "Decks").stars(30.0, 60.0, 90.0)
	b.road().lanes(2).straight(900)
	b.finish(800)
	b.section("s1").at(40)
	b.flow("decks").lane(1).kinds(["flatbed"]).speed(18).gap(3).front(54).count(30)
	b.start_on("decks", 29)
	b.flow("vans").lane(2).kinds(["van"]).speed(12).gap(4).fill(0, 400)
	var def := b.build()
	ok(LevelBuilder.problems(def).is_empty(), "the decks level is sound: %s" % [LevelBuilder.problems(def)])
	var plan := LevelPlan.make(def, "standard")
	var live := plan.live_trace()
	var start := LevelRoutes.start_vehicle(plan, 0)
	var single := LevelRoutes.search(live, start, 0.0, LevelRoutes.beginner([1]))
	var path_ok := true
	for tr: Dictionary in single.transfers:
		var from: Dictionary = live.frame_at(float(tr.t)).by_id[tr.from]
		var to: Dictionary = live.frame_at(float(tr.t)).by_id[tr.to]
		path_ok = path_ok and not (from.kind == "flatbed" and to.kind == "flatbed" and absf(float(from.side) - float(to.side)) < 0.5 and float(to.s) > float(from.s))
	ok(path_ok, "a single-jump runner never hops deck to deck along the lane (%d transfers)" % (single.transfers as Array).size())

	# Brake wave: stagger x speed must stay under the gap.
	var w1 := LevelBuilder.new()
	w1.level("wave", "Wave").stars(30.0, 60.0, 90.0)
	w1.road().lanes(2).straight(900)
	w1.finish(800)
	w1.section("s1").at(40)
	w1.flow("vans").lane(1).kinds(["van"]).speed(23).gap(3).fill(0, 400).brake_wave(5.0, 0.0, 10.0, 0.3)
	w1.start_on("vans", 0)
	var found := false
	for p: String in LevelBuilder.problems(w1.build()):
		found = found or (p.contains("brake wave") and p.contains("6.9 m"))
	ok(found, "vans 3 m apart at 23 m/s braking 0.3 s apart is refused (6.9 m of a 3 m gap): %s" % [LevelBuilder.problems(w1.build())])
	var w2 := LevelBuilder.new()
	w2.level("wave", "Wave").stars(30.0, 60.0, 90.0)
	w2.road().lanes(2).straight(900)
	w2.finish(800)
	w2.section("s1").at(40)
	w2.flow("vans").lane(1).kinds(["van"]).speed(23).gap(3).fill(0, 400).brake_wave(5.0, 0.0, 10.0, 0.08)
	w2.start_on("vans", 0)
	var clean := true
	for p: String in LevelBuilder.problems(w2.build()):
		clean = clean and not p.contains("brake wave")
	ok(clean, "0.08 s apart is accepted")
	done()
