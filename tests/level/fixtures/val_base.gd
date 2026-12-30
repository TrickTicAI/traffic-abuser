## Validator fixtures: one well-formed level (val_good.gd) and the same level
## with one mistake each (val_<rule>.gd), so each of those breaks exactly one
## hard rule. `opts` names the mistake; with no options the level is sound.
extends RefCounted

static func define_level(b: LevelBuilder, opts: Dictionary) -> void:
	b.level(String(opts.get("id", "fixture-val-good")), "Validator Fixture").world(1, 3).idea("Three lanes, a barrier arm, one checkpoint")
	b.look("night_port").music("w1").random_seed(3)
	b.road().lanes(3).straight(1000).exit("off3", 640, "right")
	var st: Array = opts.get("stars", [28.0, 30.0, 45.0])
	b.stars(st[0], st[1], st[2]).ranks(2000, 4000, 7000, 10000)
	b.finish(900)

	b.section("start").at(40)
	if not bool(opts.get("traffic", true)):
		b.start_vehicle("van", 2, 20.0)
	else:
		b.start_on("mid", 12)        # the flatbed whose front is at 40 m
		b.flow("slow").lane(1).kinds(["van", "flatbed"]).speed(16.0).gap(5.0).front(320).continuous()
		b.flow("mid").lane(2).kinds(["flatbed", "van"]).speed(20.0).gaps([6.0, 8.0]).front(250).continuous()
		b.flow("quick").lane(3).kinds(["van"]).speed(24.0).gap(9.0).front(200).continuous().jitter(1.0).take_exit("off3", 220).every(4)
	b.hazard("arm1", "barrier_arm").at(600).lanes([2, 3]).cycle(3.0, 1.0, 0.5).warn(0.8).on("easy", {"period": 3.6})
	if opts.has("gantry_sight"):
		b.hazard("g1", "low_gantry").at(700).all_lanes().param("sight", float(opts.gantry_sight))
	if opts.has("bad_type"):
		b.hazard("x1", String(opts.bad_type)).at(500).all_lanes()
	b.say("intro", "spectator", "Three lanes, one arm. Keep moving.")
	b.event("hello").at_start().narrate("intro")
	b.coin_line("c-quick", 150, 230, 3, 5, 5.0)
	b.line("safe", "safe").step(40, 2, "start flatbed").step(150, 1, "down to the slow lane")
	b.line("fast", "fast").needs("Flow 2").step(40, 2).step(120, 3, "onto the quick lane")
	b.moment("m-arm", 600, "timing", "the barrier arm")
	b.moment("m-end", 860, "payoff", "last hop to the gate")

	if bool(opts.get("checkpoint", true)):
		b.section("mid").at(460)
		b.start_vehicle("van", 1, 16.0)
		if opts.has("restart_gantry"):
			# A gantry too low for a van roof, just ahead of the restart: deadly to stand on at once.
			b.hazard("g-cp", "low_gantry").at(460.0 + float(opts.restart_gantry)).all_lanes().param("clearance", 4.5)
		if bool(opts.get("overlap", false)):
			b.flow("late").lane(2).kinds(["van"]).speed(20.0).gap(8.0).front(560).count(3)
